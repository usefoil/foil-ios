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
                .tint(Color(uiColor: FoilTheme.inkColor))
                let label = size.isAccessibilitySize ? "large" : "standard"
                try await withHost(view) { host in
                    try await self.capture(host, width: 320, name: "narrow-\(theme.rawValue)-\(label)")
                }
            }
            let sheet = TranscriptSheet(entry: entry, pending: false, copy: {}, keep: {}, delete: {})
                .environment(\.foilFinish, theme)
                .tint(Color(uiColor: FoilTheme.inkColor))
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

    private func capture(_ host: UIViewController, width: CGFloat, name: String) async throws {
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
    }
}
