import XCTest
@testable import FoilIOS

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
        keyboard.thumb.remember("Sample")
        keyboard.refresh()
        for style in [UIUserInterfaceStyle.light, .dark] {
            window.overrideUserInterfaceStyle = style
            window.layoutIfNeeded()
            XCTAssertEqual(keyboard.view.traitCollection.userInterfaceStyle, style)
            for (layout, balanced, left) in [("Balanced", true, false), ("Left", false, true), ("Right", false, false)] {
                keyboard.applyLayout(balanced: balanced, left: left)
                for width: CGFloat in [320, 375, 414, 430] {
                    let view = try XCTUnwrap(keyboard.view)
                    view.frame = CGRect(x: 0, y: 0, width: width, height: 240)
                    view.layoutIfNeeded()
                    let mic = keyboard.mic
                    XCTAssertTrue(view.hitTest(mic.center, with: nil) === mic)
                    XCTAssertEqual(mic.bounds.width, balanced ? 86 : 80)
                    XCTAssertEqual(mic.frame.midX, balanced ? width / 2 : (left ? 66 : width - 66), accuracy: 1)
                    XCTAssertEqual(mic.tintColor, Studio.gold)
                    for control in [keyboard.thumb.copy, keyboard.thumb.recent, keyboard.thumb.options] {
                        let frame = control.convert(control.bounds, to: view)
                        XCTAssertFalse(frame.intersects(mic.frame))
                        XCTAssertTrue(view.bounds.contains(frame))
                        XCTAssertTrue(view.hitTest(.init(x: frame.midX, y: frame.midY), with: nil) === control)
                    }
                    if width == 414 {
                        view.layer.displayIfNeeded()
                        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { view.layer.render(in: $0.cgContext) }
                        let pixel = try XCTUnwrap(image.cgImage?.cropping(to: CGRect(x: 2, y: 2, width: 1, height: 1)))
                        let sample = try XCTUnwrap(pixel.dataProvider?.data)
                        let brightness = try XCTUnwrap(CFDataGetBytePtr(sample))[1]
                        XCTAssertEqual(brightness < 128, style == .dark, "Rendered keyboard must match the window")
                        let attachment = XCTAttachment(image: image)
                        attachment.name = layout + (style == .light ? "Light" : "Dark")
                        attachment.lifetime = .keepAlways
                        add(attachment)
                    }
                }
            }
        }
    }
}
