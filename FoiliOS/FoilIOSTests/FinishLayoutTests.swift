import SwiftUI
import XCTest
@testable import FoilIOS

@MainActor
final class FinishLayoutTests: XCTestCase {
    private let entry = DictationHistory.Entry(
        id: UUID(), date: Date(timeIntervalSince1970: 1_700_000_000),
        text: "My thumbs just filed for early retirement."
    )

    func testNarrowSettingsAndTranscriptSheet() async throws {
        let store = try XCTUnwrap(FoilTheme.store)
        let previous = store.object(forKey: FoilTheme.key)
        defer { store.set(previous, forKey: FoilTheme.key) }
        let appearance = FoilAppearance()
        let cases: [FoilTheme] = Studio.isPad ? [.ink] : FoilTheme.allCases
        for theme in cases {
            appearance.select(theme)
            XCTAssertEqual(appearance.finish, theme)
            for size in [DynamicTypeSize.large, .accessibility3] {
                let view = NavigationStack {
                    Form {
                        AppSettingsSection(microphone: .constant(.needsPrompt), tools: {})
                    }
                    .foilForm()
                    .navigationTitle("Settings")
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { StudioBrand(finish: theme) } }
                }
                .environment(appearance)
                .environment(\.foilFinish, theme)
                .environment(\.dynamicTypeSize, size)
                .tint(theme.accent)
                let label = size.isAccessibilitySize ? "large" : "standard"
                try await withHost(view) { host in
                    try await self.capture(host, width: 320, name: "narrow-\(theme.rawValue)-\(label)")
                }
            }
            let sheet = TranscriptSheet(entry: entry, pending: false, copy: {}, keep: {}, delete: {})
                .environment(\.foilFinish, theme)
                .tint(theme.accent)
            try await withHost(sheet) { host in
                try await self.capture(host, width: 375, name: "sheet-\(theme.rawValue)")
            }
        }
        if FoilTheme.canChoose {
            appearance.select(.brushed)
            let sizes = [DynamicTypeSize.large, .accessibility3, .accessibility5].map { size in
                let row = ThemePicker().environment(appearance).environment(\.dynamicTypeSize, size)
                return UIHostingController(rootView: row).sizeThatFits(in: CGSize(width: 280, height: 900))
            }
            for size in sizes {
                XCTAssertLessThanOrEqual(size.width, 281)
                XCTAssertGreaterThanOrEqual(size.height, 44)
            }
            XCTAssertGreaterThan(sizes[1].height, sizes[0].height)
            XCTAssertGreaterThanOrEqual(sizes[2].height, sizes[1].height)
        }
    }

    func testResizingTabletHistoryKeepsTranscriptAndSelection() async throws {
        var selected: UUID? = entry.id
        let selection = Binding<UUID?>(get: { selected }, set: { selected = $0 })
        var layout: HistoryLayout?
        let history = TabletHistory(
            query: .constant("retirement"), rows: [entry], selected: selection,
            loadedRecovery: nil, copied: nil,
            status: StudioStatus(useMac: true, paired: false, verified: nil, failed: false),
            setup: {}, copy: { _ in }, delete: { _ in }
        ) { rows, current, selection in
            let _ = layout = current
            List(rows) { item in
                HistoryRow(entry: item, recovered: false, copied: false,
                           selected: item.id == selection, split: current == .split, copy: {}, open: {})
            }
        }
        let expected: [HistoryLayout] = [.compact, .column, .split, .compact]
        try await withHost(history) { host in
            for (index, width) in [375, 820, 1180, 375].enumerated() {
                try await self.capture(host, width: CGFloat(width), name: "history-resize-\(index)-\(width)")
                XCTAssertEqual(layout, expected[index])
                XCTAssertEqual(selected, self.entry.id)
                XCTAssertEqual(host.rootView.rows, [self.entry])
            }
        }
    }

    func testListeningAndEndSessionFollowFinish() async throws {
        let channel = KeyboardMicChannel()
        FoilKeyboardBridge().reset()
        for theme in FoilTheme.allCases {
            let input = SyntheticInput()
            input.level = 10
            let session = KeyboardMicSession(channel: channel, input: input)
            session.begin(provider: nil, pause: .manual)
            defer { session.end() }
            let id = try XCTUnwrap(session.status?.session)
            let request = UUID()
            try channel.send(.init(action: .start, session: id, request: request))
            session.tick()
            let mic = KeyboardMicView(session: session, microphone: .constant(.allowed), provider: nil, blocked: false)
            try await checkRecording(mic, name: "session", theme: theme)
            try await checkRecording(KeyboardHandoffView(session: session), name: "handoff", theme: theme)
            XCTAssertEqual(session.status?.phase, .recording)
            XCTAssertEqual(session.status?.request, request)
            XCTAssertEqual(input.starts, 1)
        }
    }

    private func checkRecording(_ view: some View, name: String, theme: FoilTheme) async throws {
        let content = view.background(theme.canvas).environment(\.foilFinish, theme).tint(theme.accent)
        try await withHost(content) { host in
            for style in [UIUserInterfaceStyle.light, .dark] {
                host.overrideUserInterfaceStyle = style
                let mode = style == .dark ? "dark" : "light"
                let label = "\(name)-\(theme.rawValue)-\(mode)"
                let image = try await self.capture(host, width: 390, name: label)
                XCTAssertEqual(host.traitCollection.userInterfaceStyle, style)
                // Include the meter and the stop control. Neither should carry
                // the old red accent, including a destructive-role label.
                let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
                let sample = try XCTUnwrap(CGContext(data: nil, width: 195, height: 340,
                    bitsPerComponent: 8, bytesPerRow: 195 * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                sample.draw(image, in: CGRect(x: 0, y: 0, width: 195, height: 340))
                let bytes = try XCTUnwrap(sample.data).assumingMemoryBound(to: UInt8.self)
                var blue = 0
                var red = 0
                for offset in stride(from: 0, to: 195 * 340 * 4, by: 4) {
                    let r = Int(bytes[offset]), g = Int(bytes[offset + 1]), b = Int(bytes[offset + 2])
                    if r > max(g, b) + 60 { red += 1 }
                    if b > r + 80 { blue += 1 }
                }
                XCTAssertEqual(red, 0, label)
                XCTAssertEqual(blue > 100, theme == .system, label)
            }
        }
    }

    private func withHost<Content: View>(
        _ content: Content, check: (UIHostingController<Content>) async throws -> Void
    ) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
        let window = UIWindow(windowScene: scene)
        let parent = UIViewController()
        let host = UIHostingController(rootView: content)
        window.rootViewController = parent
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)
        window.isHidden = false
        defer {
            window.isHidden = true
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        try await check(host)
    }

    @discardableResult
    private func capture(_ host: UIViewController, width: CGFloat, name: String) async throws -> CGImage {
        let view = try XCTUnwrap(host.view)
        view.frame = CGRect(x: 0, y: 0, width: width, height: 680)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        await Task.yield()
        XCTAssertEqual(view.bounds.width, width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = view.traitCollection.displayScale
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            XCTAssertTrue(view.drawHierarchy(in: view.bounds, afterScreenUpdates: true))
        }
        let pixels = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(pixels.width, Int(width * format.scale))
        let attachment = XCTAttachment(image: image)
        attachment.lifetime = .keepAlways
        attachment.name = name
        add(attachment)
        return pixels
    }
}
