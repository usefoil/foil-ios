import UIKit
import XCTest
@testable import FoilIOS

@MainActor
final class NativeKeyboardThemeTests: XCTestCase {
    func testSharedPreferenceIsReadOnPresentationAndTypingWorksWithoutAccess() throws {
        let store = try XCTUnwrap(FoilTheme.store)
        let original = store.object(forKey: FoilTheme.key)
        defer { store.set(original, forKey: FoilTheme.key) }
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        keyboard.view.frame = CGRect(x: 0, y: 0, width: 390, height: 240)
        keyboard.bridge.reset()
        defer { keyboard.channel.close(); keyboard.bridge.reset() }
        try keyboard.channel.publish(.init(session: UUID(), expires: .distantFuture, usesGroq: false, usesMac: true))

        func present(_ show: Bool) {
            keyboard.beginAppearanceTransition(show, animated: false)
            keyboard.endAppearanceTransition()
        }

        for (index, theme) in FoilTheme.allCases.enumerated() {
            keyboard.allowed = true
            store.set("ink", forKey: FoilTheme.key)
            present(true)
            XCTAssertEqual(keyboard.theme, .ink)
            store.set(theme.rawValue, forKey: FoilTheme.key)
            keyboard.refresh()
            XCTAssertEqual(keyboard.theme, .ink)
            present(false)
            present(true)
            XCTAssertEqual(keyboard.theme, Studio.isPad ? .ink : theme)
            keyboard.refresh()
            XCTAssertEqual(keyboard.theme, Studio.isPad ? .ink : theme)
            keyboard.allowed = false
            keyboard.refresh()
            XCTAssertEqual(keyboard.theme, .ink)
            present(false)
            present(true)
            defer { present(false) }
            XCTAssertEqual(keyboard.theme, .ink)
            XCTAssertTrue(keyboard.dictationView.isHidden)
            XCTAssertFalse(keyboard.typingKeys.isHidden)
            keyboard.view.layoutIfNeeded()
            let keys = keyboard.typingKeys.subviews.flatMap(\.subviews).flatMap(\.subviews).compactMap { $0 as? UIButton }
            let key = try XCTUnwrap(keys.first { $0.accessibilityIdentifier == "foil-type-a" })
            let center = key.convert(CGPoint(x: key.bounds.midX, y: key.bounds.midY), to: keyboard.view)
            XCTAssertTrue(keyboard.view.hitTest(center, with: nil) === key)
            key.sendActions(for: .touchUpInside)
            XCTAssertEqual(keyboard.insertions, Array(repeating: "a", count: index + 1))
            XCTAssertTrue(keyboard.thumb.results.isEmpty)
            XCTAssertEqual(store.string(forKey: FoilTheme.key), theme.rawValue)
        }
    }

    func testNativeSessionKeepsRequestAndStopControlThroughAppearanceChange() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        for theme in FoilTheme.allCases {
            let keyboard = TestKeyboard()
            keyboard.allowed = true
            keyboard.field = UUID()
            keyboard.loadViewIfNeeded()
            window.addSubview(keyboard.view)
            keyboard.view.frame = CGRect(x: 0, y: 0, width: 390, height: 240)
            keyboard.applyLayout(balanced: true, left: false)
            keyboard.applyTheme(theme)
            keyboard.thumb.remember("My thumbs just filed for early retirement.")
            let channel = keyboard.channel
            keyboard.bridge.reset()
            defer {
                keyboard.view.removeFromSuperview()
                channel.close()
                keyboard.bridge.reset()
            }
            var state = KeyboardMicChannel.Status(session: UUID(), expires: .distantFuture, usesGroq: false, usesMac: true)
            for style in [UIUserInterfaceStyle.light, .dark] {
                state.heartbeat = Date()
                try channel.publish(state)
                try verify(keyboard, in: window, theme: theme, style: style, recording: false)
            }
            keyboard.mic.sendActions(for: .touchUpInside)
            let command = try XCTUnwrap(channel.command())
            XCTAssertEqual(command.action, .start)
            XCTAssertEqual(command.session, state.session)
            state.request = command.request
            state.phase = .recording
            state.level = 9
            for style in [UIUserInterfaceStyle.dark, .light] {
                state.heartbeat = Date()
                state.recordingDeadline = Date().addingTimeInterval(KeyboardMicChannel.clipLimit - 6)
                try channel.publish(state)
                try verify(keyboard, in: window, theme: theme, style: style, recording: true)
                XCTAssertEqual(keyboard.target?.request, command.request)
                XCTAssertEqual(keyboard.target?.document, keyboard.field)
                XCTAssertEqual(channel.current()?.request, command.request)
            }
            keyboard.mic.sendActions(for: .touchUpInside)
            XCTAssertEqual(channel.command()?.action, .stop)
            XCTAssertEqual(channel.command()?.request, command.request)
        }
    }

    private func verify(_ keyboard: TestKeyboard, in window: UIWindow, theme: FoilTheme,
                        style: UIUserInterfaceStyle, recording: Bool) throws {
        window.overrideUserInterfaceStyle = style
        window.layoutIfNeeded()
        keyboard.refresh()
        let view = try XCTUnwrap(keyboard.view)
        view.layoutIfNeeded()
        let mic = keyboard.mic
        XCTAssertEqual(view.traitCollection.userInterfaceStyle, style)
        XCTAssertEqual(keyboard.theme, theme)
        XCTAssertNil(keyboard.recorder)
        XCTAssertFalse(mic.isHidden)
        XCTAssertTrue(mic.isEnabled)
        XCTAssertTrue(view.hitTest(mic.center, with: nil) === mic)
        XCTAssertEqual(mic.accessibilityLabel, recording ? "Stop recording" : "Tap to dictate")
        XCTAssertEqual(keyboard.clear.isHidden, !recording)
        XCTAssertEqual(keyboard.thumb.shortcuts.isHidden, recording)
        XCTAssertTrue(keyboard.thumb.balanced)
        XCTAssertEqual(view.bounds.size, CGSize(width: 390, height: 240))
        let mode = style == .light ? "light" : "dark"
        let name = recording ? "native-\(theme.rawValue)-\(mode)-stop" : "web-native-\(theme.rawValue)-\(mode)"
        let image = capture(view, name: name)

        // Inspect the actual rendered button interior, clear of the symbol and metal rim.
        let point = CGPoint(x: mic.frame.minX + 14, y: mic.frame.midY)
        let pixel = try rgb(in: image, at: point)
        let symbol = try rgb(in: image, at: mic.center)
        let chrome = !recording && theme == .chrome
        XCTAssertGreaterThan(abs(Int(symbol.green) - Int(pixel.green)), chrome ? 105 : 150, "Missing rendered symbol in \(name)")
        if recording {
            XCTAssertGreaterThan(pixel.red, 150, name)
            XCTAssertLessThan(pixel.green, 75, name)
        } else if chrome {
            XCTAssertLessThan(symbol.green, 35)
            XCTAssertGreaterThan(pixel.green, 115)
            let highlight = try rgb(in: image, at: CGPoint(x: mic.center.x + 24, y: mic.center.y - 16))
            XCTAssertNotEqual(highlight.green, pixel.green, "The dial must have a visible finish")
        } else if theme == .ink && style == .dark {
            XCTAssertGreaterThan(pixel.green, 230, name)
        } else {
            XCTAssertLessThan(pixel.green, 60, name)
        }
    }

    private func rgb(in image: UIImage, at point: CGPoint) throws -> (red: UInt8, green: UInt8, blue: UInt8) {
        let rect = CGRect(x: point.x * image.scale, y: point.y * image.scale, width: 1, height: 1)
        let pixel = try XCTUnwrap(image.cgImage?.cropping(to: rect))
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let data = try XCTUnwrap(context.data?.assumingMemoryBound(to: UInt8.self))
        return (data[0], data[1], data[2])
    }

    func testIncreasedContrastRemovesMetalFinishes() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.traitOverrides.accessibilityContrast = .normal
        let keyboard = TestKeyboard()
        window.addSubview(keyboard.view)
        defer { keyboard.view.removeFromSuperview() }
        window.layoutIfNeeded()
        for theme in FoilTheme.allCases {
            window.traitOverrides.accessibilityContrast = .normal
            window.layoutIfNeeded()
            keyboard.applyTheme(theme)
            let gradient = try XCTUnwrap(keyboard.face.layer as? CAGradientLayer)
            XCTAssertEqual(gradient.colors != nil, theme != .ink)
            window.traitOverrides.accessibilityContrast = .high
            window.layoutIfNeeded()
            XCTAssertEqual(keyboard.view.traitCollection.accessibilityContrast, .high)
            XCTAssertEqual(keyboard.theme, theme)
            XCTAssertNil(gradient.colors)
            XCTAssertNil(keyboard.mic.backgroundImage(for: .normal))
            XCTAssertNil(keyboard.thumb.space.backgroundImage(for: .normal))
            XCTAssertGreaterThanOrEqual(keyboard.typeButton.layer.borderWidth, 1.5)
        }
    }

    @discardableResult
    private func capture(_ view: UIView, name: String) -> UIImage {
        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { view.layer.render(in: $0.cgContext) }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return image
    }
}

extension NativeKeyboardThemeTests {
    func testRecentsAndOptionsPreserveContentsAndTouchTargetsAcrossAppearances() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let sample = "My thumbs just filed for early retirement."
        for theme in FoilTheme.allCases {
            let keyboard = TestKeyboard()
            let suite = "test.foil.theme.layout.\(UUID())"
            let thumb = keyboard.thumb
            thumb.preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
            keyboard.allowed = true
            keyboard.bridge.reset()
            keyboard.channel.close()
            window.addSubview(keyboard.view)
            defer {
                thumb.preferences.removePersistentDomain(forName: suite)
                keyboard.view.removeFromSuperview()
                keyboard.bridge.reset()
            }
            keyboard.view.frame = CGRect(x: 0, y: 0, width: 390, height: 240)
            keyboard.applyTheme(theme)
            keyboard.applyLayout(balanced: false, left: true)
            thumb.remember(sample)
            keyboard.refresh()
            thumb.recent.sendActions(for: .touchUpInside)
            let row = try XCTUnwrap(thumb.panel.content?.arrangedSubviews.compactMap { $0 as? UIStackView }.first)
            let add = try XCTUnwrap(row.arrangedSubviews.first { $0.accessibilityIdentifier == "foil-recent-insert-0" } as? UIButton)
            try verifyPanel(on: keyboard, in: window, control: add, name: "recents")
            XCTAssertEqual(thumb.results, [sample])
            add.sendActions(for: .touchUpInside)
            XCTAssertTrue(thumb.panel.isHidden)
            XCTAssertEqual(keyboard.insertions, [sample])

            thumb.options.sendActions(for: .touchUpInside)
            let picker = try XCTUnwrap(thumb.panel.content?.arrangedSubviews.first as? UISegmentedControl)
            XCTAssertEqual(picker.selectedSegmentIndex, 0)
            try verifyPanel(on: keyboard, in: window, control: picker, name: "options")
            XCTAssertEqual(picker.selectedSegmentIndex, 0)
            picker.selectedSegmentIndex = 1
            picker.sendActions(for: .valueChanged)
            XCTAssertTrue(thumb.panel.isHidden)
            XCTAssertTrue(thumb.balanced)
            XCTAssertTrue(thumb.preferences.bool(forKey: ThumbControls.balancedKey))
            XCTAssertEqual(thumb.results, [sample])
            XCTAssertEqual(keyboard.theme, theme)
        }
    }

    private func verifyPanel(on keyboard: TestKeyboard, in window: UIWindow, control: UIControl, name: String) throws {
        let view = try XCTUnwrap(keyboard.view)
        let panel = keyboard.thumb.panel
        for style in [UIUserInterfaceStyle.light, .dark] {
            window.overrideUserInterfaceStyle = style
            window.layoutIfNeeded()
            view.layoutIfNeeded()
            XCTAssertFalse(panel.isHidden)
            XCTAssertTrue(panel.accessibilityViewIsModal)
            XCTAssertFalse(keyboard.dictationView.isUserInteractionEnabled)
            XCTAssertTrue(control.isDescendant(of: panel))
            let frame = control.convert(control.bounds, to: view)
            XCTAssertTrue(view.bounds.contains(frame))
            XCTAssertGreaterThanOrEqual(frame.height, 44)
            let hit = try XCTUnwrap(view.hitTest(CGPoint(x: frame.midX, y: frame.midY), with: nil))
            XCTAssertTrue(hit === control || hit.isDescendant(of: control))
            let mode = style == .light ? "light" : "dark"
            capture(view, name: "\(name)-\(keyboard.theme.rawValue)-\(mode)")
        }
    }
}
