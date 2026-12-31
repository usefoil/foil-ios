import SwiftUI
import XCTest
@testable import FoilIOS

// A detached keyboard has no system material. Supply a known backing so an
// opaque strip at either edge is detectable even when the colors look similar.
@MainActor
func renderHostedKeyboard(_ view: UIView, file: StaticString = #filePath, line: UInt = #line) -> UIImage {
    let dark = view.traitCollection.userInterfaceStyle == .dark
    let host = FoilTheme.color(dark ? 0x303033 : 0xDDDDDF)
    let image = UIGraphicsImageRenderer(bounds: view.bounds).image { context in
        host.setFill()
        context.fill(view.bounds)
        view.layer.render(in: context.cgContext)
    }
    for y in [CGFloat(0.5), view.bounds.height - 0.5] {
        for x in [CGFloat(1), view.bounds.midX, view.bounds.width - 1] {
            let green = keyboardGreen(image, at: CGPoint(x: x, y: y))
            XCTAssertEqual(green, dark ? 0x30 : 0xDD, accuracy: 1, "Keyboard edge at \(x), \(y)", file: file, line: line)
        }
    }
    return image
}

func keyboardRGB(in image: UIImage, at point: CGPoint) throws -> (red: UInt8, green: UInt8, blue: UInt8) {
    let rect = CGRect(x: point.x * image.scale, y: point.y * image.scale, width: 1, height: 1)
    let pixel = try XCTUnwrap(image.cgImage?.cropping(to: rect))
    let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: colorSpace,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    let data = try XCTUnwrap(context.data?.assumingMemoryBound(to: UInt8.self))
    return (data[0], data[1], data[2])
}

private func keyboardGreen(_ image: UIImage, at point: CGPoint) -> Int {
    (try? keyboardRGB(in: image, at: point)).map { Int($0.green) } ?? -1
}

@MainActor
final class StudioTests: XCTestCase {
    func testOnlyVerifiedCurrentMacGetsConnectedLabel() {
        let mac = MacConnection(name: "Studio computer", model: "Small English")
        for useMac in [false, true] {
            for paired in [false, true] {
                for failed in [false, true] {
                    for verified in [nil, mac] {
                        let status = StudioStatus(useMac: useMac, paired: paired, verified: verified, failed: failed)
                        let expected = useMac && paired && !failed && verified != nil
                        XCTAssertEqual(status.connected, expected)
                        XCTAssertEqual(status.state == "Connected", expected)
                        XCTAssertEqual(status.title == mac.name, expected)
                        XCTAssertEqual(status.detail == mac.model, expected)
                    }
                }
            }
        }
    }

    func testCompactStatusDistinguishesCheckingFromOffline() {
        func label(paired: Bool, failed: Bool, verified: MacConnection? = nil) -> String {
            StudioStatus(useMac: true, paired: paired, verified: verified, failed: failed).compactTitle
        }
        XCTAssertEqual(label(paired: false, failed: false), "Pair your Mac")
        XCTAssertEqual(label(paired: true, failed: false), "Checking…")
        XCTAssertEqual(label(paired: true, failed: true), "Offline")
        let mac = MacConnection(name: "Studio computer", model: "Small English")
        XCTAssertEqual(label(paired: true, failed: false, verified: mac), "Connected")
    }

    func testTabletLayoutTracksWindowAndAccessibilitySize() {
        XCTAssertEqual(HistoryLayout.tablet(width: 375, accessibility: false), .compact)
        XCTAssertEqual(HistoryLayout.tablet(width: 834, accessibility: false), .column)
        XCTAssertEqual(HistoryLayout.tablet(width: 900, accessibility: false), .split)
        XCTAssertEqual(HistoryLayout.tablet(width: 1210, accessibility: true), .column)
    }

    func testStudioMarkAndColors() {
        XCTAssertEqual(Studio.mark.renderingMode, .alwaysTemplate)
        XCTAssertEqual(Studio.mark.size, CGSize(width: 23, height: 18))
        for color in [Studio.accent, Studio.surface, Studio.paper, Studio.keyboard, Studio.key] {
            XCTAssertNotEqual(color.resolvedColor(with: .init(userInterfaceStyle: .light)),
                              color.resolvedColor(with: .init(userInterfaceStyle: .dark)))
        }
    }
}

extension StudioTests {
    func testKeyboardLayoutsKeepMicTappableInBothAppearances() throws {
        let channel = KeyboardMicChannel()
        let bridge = FoilKeyboardBridge()
        bridge.reset()
        defer { channel.close(); bridge.reset() }
        try channel.publish(.init(session: UUID(), expires: Date().addingTimeInterval(300),
                                  usesGroq: false, usesMac: true))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        window.addSubview(keyboard.view)
        defer { keyboard.view.removeFromSuperview() }
        keyboard.thumb.remember("My thumbs just filed for early retirement.")
        keyboard.refresh()
        var cases = 0
        for theme in FoilTheme.allCases {
            keyboard.applyTheme(theme)
            cases += try checkKeyboardLayouts(keyboard, in: window, theme: theme)
        }
        XCTAssertEqual(cases, 240)
    }

    private func checkKeyboardLayouts(_ keyboard: TestKeyboard, in window: UIWindow, theme: FoilTheme) throws -> Int {
        var cases = 0
        for style in [UIUserInterfaceStyle.light, .dark] {
            window.overrideUserInterfaceStyle = style
            window.layoutIfNeeded()
            XCTAssertEqual(keyboard.view.traitCollection.userInterfaceStyle, style)
            for (layout, balanced, left) in [("Balanced", true, false), ("Left", false, true), ("Right", false, false)] {
                keyboard.applyLayout(balanced: balanced, left: left)
                for width: CGFloat in [320, 375, 414, 430, 524, 834, 1210, 1376] {
                    let view = try XCTUnwrap(keyboard.view)
                    view.frame = CGRect(x: 0, y: 0, width: width, height: 240)
                    view.layoutIfNeeded()
                    let mic = keyboard.mic
                    XCTAssertEqual(keyboard.face.isHidden, theme == .ink || theme == .system)
                    XCTAssertTrue(keyboard.face.frame.contains(mic.frame))
                    XCTAssertTrue(keyboard.face.frame.contains(keyboard.thumb.shortcuts.frame))
                    XCTAssertGreaterThan(keyboard.detail.frame.minY, keyboard.face.frame.maxY)
                    XCTAssertTrue(view.hitTest(mic.center, with: nil) === mic)
                    XCTAssertEqual(mic.bounds.width, balanced ? 86 : 80)
                    XCTAssertEqual(mic.frame.midX, balanced ? width / 2 : (left ? 66 : width - 66), accuracy: 1)
                    cases += 1
                    let icon: UIColor = switch theme {
                    case .ink: FoilTheme.paper
                    case .brushed, .folded, .system: .white
                    case .chrome: FoilTheme.color(0x060607)
                    }
                    XCTAssertEqual(mic.tintColor.resolvedColor(with: view.traitCollection),
                                   icon.resolvedColor(with: view.traitCollection))
                    for control in [keyboard.thumb.copy, keyboard.thumb.recent, keyboard.thumb.options] {
                        let frame = control.convert(control.bounds, to: view)
                        XCTAssertFalse(frame.intersects(mic.frame))
                        XCTAssertTrue(view.bounds.contains(frame))
                        XCTAssertTrue(view.hitTest(.init(x: frame.midX, y: frame.midY), with: nil) === control)
                    }
                    if Studio.isPad {
                        let span = keyboard.thumb.shortcuts.bounds.width
                        XCTAssertLessThanOrEqual(span, 420)
                        XCTAssertEqual(keyboard.thumb.keys.bounds.width, min(width - 18, 900), accuracy: 1)
                        if !balanced {
                            XCTAssertLessThan(abs(keyboard.detail.frame.midX - mic.frame.midX), 160)
                        }
                    }
                    if width == 414 || (Studio.isPad && width == 1210) {
                        view.layer.displayIfNeeded()
                        let image = renderHostedKeyboard(view)
                        let brightness = keyboardGreen(image, at: CGPoint(x: 20, y: mic.frame.midY))
                        switch theme {
                        case .ink, .system:
                            XCTAssertEqual(brightness, style == .dark ? 0x30 : 0xDD, accuracy: 1)
                        case .folded:
                            XCTAssertEqual(brightness < 128, style == .dark, "Rendered keyboard must match the window")
                        case .brushed:
                            XCTAssertGreaterThan(brightness, 120)
                            XCTAssertLessThan(brightness, 225)
                        case .chrome:
                            XCTAssertLessThan(brightness, 65)
                        }
                        let attachment = XCTAttachment(image: image)
                        attachment.name = "layout-\(theme.rawValue)-\(Int(width))-\(layout)-" + (style == .light ? "light" : "dark")
                        attachment.lifetime = .keepAlways
                        add(attachment)
                    }
                }
            }
            keyboard.updateTyping(access: true, canToggle: false)
            keyboard.prefersTyping = true
            keyboard.updateTyping(access: true, canToggle: true)
            for width: CGFloat in [375, 834, 1210] {
                let view = try XCTUnwrap(keyboard.view)
                view.frame = .init(x: 0, y: 0, width: width, height: 240)
                view.layoutIfNeeded()
                let keys = keyboard.typingKeys
                XCTAssertFalse(keys.isHidden)
                XCTAssertEqual(keys.frame.midX, width / 2, accuracy: 1)
                XCTAssertEqual(keys.bounds.width, Studio.isPad ? min(width - 10, 900) : width - 10, accuracy: 1)
                let buttons = keys.subviews.flatMap(\.subviews).flatMap(\.subviews).compactMap { $0 as? UIButton }
                XCTAssertGreaterThanOrEqual(buttons.count, 26)
                for key in buttons where !key.isHidden {
                    let center = key.convert(CGPoint(x: key.bounds.midX, y: key.bounds.midY), to: view)
                    XCTAssertTrue(view.hitTest(center, with: nil) === key)
                }
                if width == 375 || (Studio.isPad && width == 1210) {
                    let image = renderHostedKeyboard(view)
                    let attachment = XCTAttachment(image: image)
                    attachment.name = "typing-\(theme.rawValue)-\(Int(width))-" + (style == .light ? "light" : "dark")
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
            keyboard.prefersTyping = false
            keyboard.updateTyping(access: true, canToggle: true)
        }
        return cases
    }
}

extension StudioTests {
    func testClearingSearchDoesNotReplayRecovery() throws {
        let recent = DictationHistory.Entry(id: UUID(), date: Date(), text: "Recovered note")
        let older = DictationHistory.Entry(id: UUID(), date: Date().addingTimeInterval(-60), text: "Train tickets")
        var selected: UUID?
        let selection = Binding<UUID?>(get: { selected }, set: { selected = $0 })
        func history(_ rows: [DictationHistory.Entry], recovered: UUID?, query: String = "") -> some View {
            TabletHistory(query: .constant(query), rows: rows, selected: selection,
                          loadedRecovery: recovered, copied: nil,
                          status: StudioStatus(useMac: true, paired: false, verified: nil, failed: false),
                          setup: {}, copy: { _ in }, delete: { _ in }) { entries, _, _ in
                List(entries) { Text($0.text).id($0.id) }
            }
        }

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: history([older], recovered: nil))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        host.rootView = history([recent, older], recovered: recent.id)
        host.view.layoutIfNeeded()
        XCTAssertEqual(selected, recent.id)
        selected = older.id
        host.rootView = history([older], recovered: recent.id, query: "Train")
        host.view.layoutIfNeeded()
        host.rootView = history([recent, older], recovered: recent.id)
        host.view.layoutIfNeeded()
        XCTAssertEqual(selected, older.id)
    }
}

extension StudioTests {
    /// Diagnostic sample for comparing simulator fixtures on the same host. These
    /// readings include the host app and XCTest, so no device memory budget is inferred.
    func testKeyboardRefreshAndFinishChangeCost() throws {
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.channel.close()
        keyboard.bridge.reset()
        defer { keyboard.bridge.reset() }
        let view = try XCTUnwrap(keyboard.view)
        view.frame = CGRect(x: 0, y: 0, width: 390, height: 240)
        let originalMic = keyboard.mic
        let originalKeys = keyboard.typingKeys
        let originalSubviews = view.subviews.count
        let iterations = 50
        var rows = ["Scope: simulator XCTest process, 390 x 240 pt, Full Access fixture, no session or pairing.",
                    "Theme,refreshes,elapsed_ms,mean_ms,footprint_before_bytes,footprint_after_bytes"]
        for theme in FoilTheme.allCases {
            keyboard.applyTheme(theme)
            keyboard.refresh()
            view.layoutIfNeeded()
        }
        for theme in FoilTheme.allCases {
            let before = footprint()
            keyboard.applyTheme(theme)
            let start = CACurrentMediaTime()
            for _ in 0..<iterations {
                autoreleasepool {
                    keyboard.refresh()
                    view.setNeedsLayout()
                    view.layoutIfNeeded()
                }
            }
            let elapsed = (CACurrentMediaTime() - start) * 1_000
            XCTAssertEqual(keyboard.theme, theme)
            XCTAssertTrue(keyboard.mic === originalMic)
            XCTAssertTrue(keyboard.typingKeys === originalKeys)
            XCTAssertEqual(view.subviews.count, originalSubviews)
            XCTAssertNil(keyboard.recorder)
            rows.append("\(theme.rawValue),\(iterations),\(elapsed),\(elapsed / Double(iterations)),\(before),\(footprint())")
        }
        let attachment = XCTAttachment(string: rows.joined(separator: "\n"))
        attachment.name = "native-metrics"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func footprint() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? String(info.phys_footprint) : "unavailable"
    }
}
