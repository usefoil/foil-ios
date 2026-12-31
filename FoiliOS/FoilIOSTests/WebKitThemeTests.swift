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
        // At the top of a phone, the status bar can inset a centered 86pt
        // WKWebView by 3pt. Host the keyboard in the lower safe area as in use.
        let height = KeyboardViewController.inputHeight
        let safeBottom = window.bounds.maxY - window.safeAreaInsets.bottom
        keyboard.view.frame = CGRect(x: 0, y: safeBottom - height, width: 390, height: height)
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
            // Exercise both side positions and the larger center control. Keep the
            // wide keyboard's button on the left so it is visible even on the phone.
            for (width, high) in [(320, false), (390, false), (834, false), (390, true)] {
                window.traitOverrides.accessibilityContrast = high ? .high : .normal
                keyboard.view.frame.size.width = CGFloat(width)
                keyboard.applyLayout(balanced: width == 390, left: width == 834)
                for theme in FoilTheme.allCases {
                    keyboard.applyTheme(theme)
                    for mode in [UIUserInterfaceStyle.light, .dark] {
                        window.overrideUserInterfaceStyle = mode
                        window.layoutIfNeeded()
                        keyboard.refresh()
                        keyboard.view.layoutIfNeeded()
                        let sample = Sample(width: width, high: high, theme: theme, mode: mode, recording: recording)
                        try await capture(keyboard, web: web, sample: sample)
                        XCTAssertTrue(keyboard.recorder === recorder, sample.name)
                        XCTAssertTrue(keyboard.recorder?.view === web, sample.name)
                        XCTAssertEqual(keyboard.recorderInstance, instance, sample.name)
                        XCTAssertEqual(keyboard.directID, clip, sample.name)
                        XCTAssertEqual(keyboard.directPhase, recording ? .recording : .ready, sample.name)
                        XCTAssertNil(keyboard.channel.current(), sample.name)
                    }
                }
            }
        }

        // A second real button click stops the stub. No audio blob or upload is produced.
        _ = try await web.evaluateJavaScript("window.originalButton.click(); true")
        try await waitFor("stop event") { keyboard.directPhase == .finishing }
        let stopped = try await web.evaluateJavaScript("window.originalClip.recorder.state === 'inactive'")
        XCTAssertEqual(stopped as? Bool, true)
        let processing = try await web.evaluateJavaScript("""
            window.originalButton.disabled && window.originalButton.getAttribute('aria-label') === 'Transcribing…'
                && getComputedStyle(window.originalButton).opacity === '1'
                && getComputedStyle(document.querySelector('.wave')).display !== 'none'
                && getComputedStyle(document.querySelector('.mic')).display === 'none'
            """)
        XCTAssertEqual(processing as? Bool, true)
        XCTAssertNil(keyboard.transfer)
        XCTAssertTrue(keyboard.directAudio.isEmpty)
    }

    private struct Sample {
        let width: Int
        let high: Bool
        let theme: FoilTheme
        let mode: UIUserInterfaceStyle
        let recording: Bool

        var appearance: String { mode == .dark ? "dark" : "light" }
        var contrast: String { high ? "high" : "normal" }
        var diameter: Int { width == 390 ? 86 : 80 }
        var name: String {
            let state = recording ? "stop" : "ready"
            return "webkit-\(theme.rawValue)-\(appearance)-\(state)-\(width)" + (high ? "-high" : "")
        }
    }

    private func capture(_ keyboard: TestKeyboard, web: WKWebView, sample: Sample) async throws {
        let name = sample.name
        let window = try XCTUnwrap(web.window)
        let frame = web.convert(web.bounds, to: window)
        XCTAssertTrue(window.bounds.inset(by: window.safeAreaInsets).contains(frame), "\(name) \(frame) outside safe area")
        XCTAssertEqual(web.safeAreaInsets, .zero, name)
        var observed = ""
        try await waitFor(name, diagnostic: "\(observed), native \(frame), insets \(web.safeAreaInsets)") {
            let style = try await web.evaluateJavaScript("""
                (() => {
                    const data = window.originalButton.dataset;
                    return [data.finish, data.appearance, data.contrast, innerWidth, innerHeight].join('-');
                })()
                """)
            let size = "\(sample.diameter)-\(sample.diameter)"
            observed = style as? String ?? "missing DOM"
            return observed == "\(sample.theme.rawValue)-\(sample.appearance)-\(sample.contrast)-\(size)"
        }
        XCTAssertEqual(web.traitCollection.userInterfaceStyle, sample.mode, name)
        XCTAssertEqual(keyboard.view.bounds.width, CGFloat(sample.width), name)
        XCTAssertEqual(web.frame, keyboard.mic.frame, name)
        XCTAssertEqual(web.bounds.width, CGFloat(sample.diameter), name)
        XCTAssertEqual(web.bounds.height, CGFloat(sample.diameter), name)
        let expectedX: CGFloat = sample.width == 390 ? 195 : (sample.width == 320 ? 254 : 66)
        XCTAssertEqual(web.frame.midX, expectedX, accuracy: 1, name)
        // Check the center and all four corners of a 44pt target through both
        // UIKit and WebKit, including after the host resized a live recorder.
        for (x, y) in [(0, 0), (-22, -22), (-22, 22), (22, -22), (22, 22)] {
            let local = CGPoint(x: web.bounds.midX + CGFloat(x), y: web.bounds.midY + CGFloat(y))
            let point = web.convert(local, to: window)
            let hit = try XCTUnwrap(window.hitTest(point, with: nil), name)
            XCTAssertTrue(hit === web || hit.isDescendant(of: web), name)
        }
        let status = try await web.evaluateJavaScript("""
            (() => {
                const button = window.originalButton;
                for (const [x,y] of [[0,0],[-22,-22],[-22,22],[22,-22],[22,22]]) {
                    const target = document.elementFromPoint(innerWidth / 2 + x, innerHeight / 2 + y);
                    if (target?.closest('button') !== button || button.disabled) return 'not tappable';
                }
                if (\(sample.recording) && (!window.originalClip || active !== window.originalClip ||
                    active.recorder.state !== 'recording' || window.syntheticStarts !== 1)) return 'lost clip';
                if (\(sample.high) && getComputedStyle(button).backgroundImage !== 'none') return 'not flat';
                return button.getAttribute('aria-label');
            })()
            """)
        XCTAssertEqual(status as? String, sample.recording ? "Stop recording" : "Dictate to Mac", name)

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
        if !sample.high {
            let attachment = XCTAttachment(image: snapshot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let image = try XCTUnwrap(snapshot.cgImage)
        try checkAppearance(image, sample: sample)
    }

    private func checkAppearance(_ image: CGImage, sample: Sample) throws {
        let name = sample.name
        let fill: Int
        let glyph: Int
        switch sample.theme {
        case .ink:
            fill = sample.mode == .dark ? 0xffffff : 0x0a0a0b
            glyph = sample.mode == .dark ? 0x0a0a0b : 0xffffff
        case .brushed:
            fill = sample.high ? 0x070708 : 0x18181c
            glyph = 0xffffff
            if !sample.high { try assertPixel(image, x: 0.03, rgb: 0xe3e4e6, name: name) }
        case .folded:
            fill = sample.high ? 0x0b0b0e : 0x08080a
            glyph = 0xffffff
            if sample.high {
                let edge = sample.mode == .dark ? 0xd1d2d7 : 0x55555a
                try assertPixel(image, x: 0.013, rgb: edge, name: name)
            } else {
                try assertMachinedSilver(image, radius: 0.47, name: name)
            }
        case .chrome:
            fill = 0xefeff1
            glyph = 0x060607
            if !sample.high { try assertPixel(image, x: 0.03, rgb: 0x09090a, name: name) }
        case .system:
            fill = sample.high ? 0x004faf : (sample.mode == .dark ? 0x006cdf : 0x0066d8)
            glyph = 0xffffff
        }
        if sample.recording {
            // The stop square is wider than the microphone stem.
            try assertPixel(image, x: 0.38, rgb: glyph, name: name)
        }
        if sample.theme == .chrome && !sample.high {
            try assertMachinedSilver(image, radius: 0.33, name: name)
        } else {
            let brushedGradient = sample.theme == .brushed && !sample.high
            try assertPixel(image, x: 0.25, rgb: fill, name: name, gradient: brushedGradient)
        }
        try assertPixel(image, x: 0.5, rgb: glyph, name: name)
    }

    // Sample two known opposing tones of the conic dial, away from the icon.
    // The fine circular grooves vary with display scale, so verify the range and separation.
    private func assertMachinedSilver(_ image: CGImage, radius: CGFloat, name: String) throws {
        func tone(_ degrees: CGFloat) throws -> Int {
            let angle = degrees * .pi / 180
            let rgba = try pixel(image, x: 0.5 + radius * sin(angle), y: 0.5 - radius * cos(angle))
            XCTAssertEqual(rgba[3], 255, name)
            let rgb = rgba.prefix(3)
            XCTAssertLessThan((rgb.max() ?? 255) - (rgb.min() ?? 0), 20, name)
            return rgb.reduce(0, +) / 3
        }
        let bright = try tone(178)
        let dark = try tone(124)
        XCTAssertGreaterThan(bright, 215, name)
        XCTAssertTrue((110...170).contains(dark), "\(name) silver shadow \(dark)")
        XCTAssertGreaterThan(bright - dark, 65, name)
    }

    private func assertPixel(_ image: CGImage, x: CGFloat, rgb: Int, name: String, gradient: Bool = false) throws {
        // WebKit dithers the brushed gradient, including an occasional 254 alpha.
        // Require opaque average coverage and verify each whole pixel's color.
        let radius = gradient ? 1 : 0
        var opacity = 0
        let count = (radius * 2 + 1) * (radius * 2 + 1)
        for dy in -radius...radius {
            for dx in -radius...radius {
                let rgba = try pixel(image, x: x, y: 0.5, dx: dx, dy: dy)
                XCTAssertGreaterThanOrEqual(rgba[3], gradient ? 254 : 255, name)
                opacity += rgba[3]
                for (channel, actual) in rgba.prefix(3).enumerated() {
                    let expected = (rgb >> (16 - channel * 8)) & 255
                    XCTAssertEqual(actual, expected, accuracy: 8, "\(name) x=\(x) channel=\(channel)")
                }
            }
        }
        XCTAssertEqual((opacity + count / 2) / count, 255, "\(name) x=\(x)")
    }

    private func pixel(_ image: CGImage, x: CGFloat, y: CGFloat, dx: Int = 0, dy: Int = 0) throws -> [Int] {
        let rect = CGRect(x: floor(CGFloat(image.width) * x) + CGFloat(dx),
                          y: floor(CGFloat(image.height) * y) + CGFloat(dy), width: 1, height: 1)
        let pixel = try XCTUnwrap(image.cropping(to: rect))
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return [Int(data[0]), Int(data[1]), Int(data[2]), Int(data[3])]
    }

    private func waitFor(_ condition: String, diagnostic: @autoclosure () -> String = "",
                         until predicate: () async throws -> Bool) async throws {
        for _ in 0..<120 {
            if try await predicate() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        let message = "Timed out waiting for \(condition). Last observation \(diagnostic())"
        struct WaitFailure: Error, CustomStringConvertible { let description: String }
        throw WaitFailure(description: message)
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
                start() {
                    window.syntheticStarts++;
                    this.state = 'recording';
                    // Freeze this synthetic take after the page installs its timers.
                    // No saved pause preference or elapsed time can stop the fixture.
                    queueMicrotask(() => {
                        clearInterval(window.originalClip.meter);
                        clearTimeout(window.originalClip.limit);
                    });
                }
                stop() { this.state = 'inactive'; }
            }});
            window.originalButton.click();
            window.originalClip = active;
            return true;
        })()
        """
}
