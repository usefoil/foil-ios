import WebKit
import XCTest
@testable import FoilIOS

@MainActor
final class WebKitThemeTests: XCTestCase {
    func testDirectButtonKeepsItsPageAndClipAcrossStyleChanges() async throws {
        let page = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Record", withExtension: "html"))
        let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let shipped = plugIns.appendingPathComponent("Foil Keyboard.appex/Record.html")
        XCTAssertTrue(try Data(contentsOf: page) == Data(contentsOf: shipped))

        let keyboard = TestKeyboard()
        keyboard.channel.close()
        keyboard.bridge.reset()
        keyboard.allowed = true
        keyboard.field = UUID()
        keyboard.recorderPage = page
        keyboard.pairingStore = FoilKeychainItem(service: "test.foil.web", account: UUID().uuidString)
        let mac = try WiFiPairing(address: "192.168.1.9", port: 4321, key: Data(repeating: 2, count: 32))
        try keyboard.pairingStore.save(mac.code)
        defer {
            try? keyboard.pairingStore.clear()
            keyboard.channel.close()
            keyboard.bridge.reset()
        }

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.traitOverrides.accessibilityContrast = .normal
        let host = UIViewController()
        window.rootViewController = host
        host.addChild(keyboard)
        host.view.addSubview(keyboard.view)
        keyboard.view.frame = CGRect(x: 0, y: 0, width: 390, height: 240)
        keyboard.didMove(toParent: host)
        window.isHidden = false
        defer {
            window.isHidden = true
            keyboard.stopDirect()
            keyboard.willMove(toParent: nil)
            keyboard.view.removeFromSuperview()
            keyboard.removeFromParent()
        }
        try await waitFor("keyboard presentation") { keyboard.recorder != nil }
        keyboard.applyLayout(balanced: true, left: false)
        keyboard.view.layoutIfNeeded()
        let recorder = try XCTUnwrap(keyboard.recorder)
        let instance = try XCTUnwrap(keyboard.recorderInstance)
        let web = recorder.view
        try await waitFor("local page ready") { keyboard.directPhase == .ready && !web.isLoading }
        XCTAssertEqual(web.url, page)
        XCTAssertNil(keyboard.channel.current())
        XCTAssertTrue(keyboard.directMac?.code == mac.code)
        XCTAssertTrue(keyboard.mic.isHidden)
        XCTAssertFalse(keyboard.fallback.isHidden)
        _ = try await web.evaluateJavaScript("window.originalButton = document.querySelector('button'); true")

        for recording in [false, true] {
            if recording {
                // Only the JS media interfaces are faked. The production click handler,
                // bridge, native route, animation state and DOM all run unchanged.
                _ = try await web.evaluateJavaScript(Self.syntheticStart)
                try await waitFor("synthetic start") { keyboard.directPhase == .recording }
                XCTAssertTrue(keyboard.fallback.isHidden)
            }
            let clip = keyboard.directID
            XCTAssertEqual(clip != nil, recording)
            for theme in [FoilTheme.ink, .brushed] {
                keyboard.applyTheme(theme)
                for mode in [UIUserInterfaceStyle.light, .dark] {
                    window.overrideUserInterfaceStyle = mode
                    window.layoutIfNeeded()
                    keyboard.refresh()
                    keyboard.view.layoutIfNeeded()
                    try await capture(keyboard, web: web, theme: theme, mode: mode, recording: recording)
                    XCTAssertTrue(keyboard.recorder === recorder)
                    XCTAssertTrue(keyboard.recorder?.view === web)
                    XCTAssertEqual(keyboard.recorderInstance, instance)
                    XCTAssertEqual(keyboard.directID, clip)
                    XCTAssertEqual(keyboard.directPhase, recording ? .recording : .ready)
                }
            }
        }

        // More contrast removes the metal rim, even during this same recording.
        window.traitOverrides.accessibilityContrast = .high
        window.layoutIfNeeded()
        try await waitFor("flat high-contrast stop") {
            let flat = try await web.evaluateJavaScript("""
                window.originalButton.dataset.contrast === 'high' &&
                    getComputedStyle(window.originalButton).boxShadow === 'none' && active === window.originalClip
                """)
            return flat as? Bool == true
        }

        // A second real button click stops the stub. No audio blob or upload is produced.
        _ = try await web.evaluateJavaScript("window.originalButton.click(); true")
        try await waitFor("stop event") { keyboard.directPhase == .finishing }
        let stopped = try await web.evaluateJavaScript("window.originalClip.recorder.state === 'inactive'")
        XCTAssertEqual(stopped as? Bool, true)
        XCTAssertNil(keyboard.transfer)
        XCTAssertTrue(keyboard.directAudio.isEmpty)
    }

    private func capture(_ keyboard: TestKeyboard, web: WKWebView, theme: FoilTheme,
                         mode: UIUserInterfaceStyle, recording: Bool) async throws {
        let appearance = mode == .dark ? "dark" : "light"
        let name = "webkit-\(theme.rawValue)-\(appearance)-\(recording ? "stop" : "ready")"
        try await waitFor(name) {
            let style = try await web.evaluateJavaScript("""
                window.originalButton.dataset.finish + '-' + window.originalButton.dataset.appearance
                """)
            return style as? String == "\(theme.rawValue)-\(appearance)"
        }
        XCTAssertEqual(web.traitCollection.userInterfaceStyle, mode)
        XCTAssertEqual(web.frame, keyboard.mic.frame)
        XCTAssertGreaterThanOrEqual(web.bounds.width, 44)
        let point = web.convert(CGPoint(x: web.bounds.midX, y: web.bounds.midY), to: keyboard.view)
        let hit = try XCTUnwrap(keyboard.view.hitTest(point, with: nil))
        XCTAssertTrue(hit === web || hit.isDescendant(of: web), name)
        let status = try await web.evaluateJavaScript("""
            (() => {
                const target = document.elementFromPoint(innerWidth / 2, innerHeight / 2)?.closest('button');
                if (!target || target !== window.originalButton || target.disabled) return 'not tappable';
                if (\(recording) && (!window.originalClip || active !== window.originalClip ||
                    active.recorder.state !== 'recording' || window.syntheticStarts !== 1)) return 'lost clip';
                return target.getAttribute('aria-label');
            })()
            """)
        XCTAssertEqual(status as? String, recording ? "Stop recording" : "Dictate to Mac", name)

        // An updated DOM can still have the previous frame in the compositor.
        // Cross a paint boundary before sampling WebKit's actual rendered pixels.
        let didPaint = try await web.callAsyncJavaScript("""
            return await new Promise((resolve, reject) => {
                const limit = setTimeout(() => reject('No WebKit paint'), 3000);
                requestAnimationFrame(() => requestAnimationFrame(() => {
                    clearTimeout(limit);
                    resolve(true);
                }));
            });
            """, contentWorld: .page)
        XCTAssertEqual(didPaint as? Bool, true, name)
        let configuration = WKSnapshotConfiguration()
        configuration.afterScreenUpdates = true
        let snapshot = try await web.takeSnapshot(configuration: configuration)
        let attachment = XCTAttachment(image: snapshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let image = try XCTUnwrap(snapshot.cgImage)
        let darkInk = mode == .dark && theme == .ink
        let fill = recording ? 0xbf1d28 : (theme == .brushed ? 0x18181c : (darkInk ? 0xffffff : 0x0a0a0b))
        try assertPixel(image, x: 0.25, rgb: fill, name: name)
        try assertPixel(image, x: 0.5, rgb: !recording && darkInk ? 0x0a0a0b : 0xffffff, name: name)
        if theme == .brushed { try assertPixel(image, x: 0.03, rgb: 0xe3e4e6, name: name) }
    }

    private func assertPixel(_ image: CGImage, x: CGFloat, rgb: Int, name: String) throws {
        let rect = CGRect(x: floor(CGFloat(image.width) * x), y: CGFloat(image.height / 2), width: 1, height: 1)
        let pixel = try XCTUnwrap(image.cropping(to: rect))
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        XCTAssertEqual(data[3], 255, name)
        for channel in 0...2 {
            let expected = (rgb >> (16 - channel * 8)) & 255
            XCTAssertEqual(Int(data[channel]), expected, accuracy: 8, "\(name) x=\(x) channel=\(channel)")
        }
    }

    private func waitFor(_ condition: String, until predicate: () async throws -> Bool) async throws {
        for _ in 0..<120 {
            if try await predicate() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw NSError(domain: "WebKitThemeTests", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Timed out waiting for \(condition)"])
    }

    // Install the stubs and dispatch in the same JS turn so a new document can
    // never receive the start click without first replacing all capture APIs.
    private static let syntheticStart = """
        (() => {
            const track = { stop() {} };
            const stream = { getTracks: () => [track], getAudioTracks: () => [track] };
            Object.defineProperty(navigator, 'mediaDevices', { value: { getUserMedia: async () => stream } });
            Object.defineProperty(window, 'AudioContext', { value: class {
                async resume() {}
                async close() {}
                createMediaStreamSource() { return { connect() {} }; }
                createAnalyser() { return { getFloatTimeDomainData: samples => samples.fill(0) }; }
            }});
            window.syntheticStarts = 0;
            Object.defineProperty(window, 'MediaRecorder', { value: class {
                static isTypeSupported() { return true; }
                start() { window.syntheticStarts++; this.state = 'recording'; }
                stop() { this.state = 'inactive'; }
            }});
            window.originalButton.click();
            window.originalClip = active;
            return true;
        })()
        """
}
