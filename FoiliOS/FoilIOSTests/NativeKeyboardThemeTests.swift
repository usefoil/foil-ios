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

        store.set("ink", forKey: FoilTheme.key)
        present(true)
        XCTAssertEqual(keyboard.theme, .ink)
        store.set("brushed", forKey: FoilTheme.key)
        keyboard.refresh()
        XCTAssertEqual(keyboard.theme, .ink)
        present(false)
        present(true)
        XCTAssertEqual(keyboard.theme, Studio.isPad ? .ink : .brushed)
        keyboard.refresh()
        XCTAssertEqual(keyboard.theme, Studio.isPad ? .ink : .brushed)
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
        XCTAssertEqual(keyboard.insertions, ["a"])
        XCTAssertTrue(keyboard.thumb.results.isEmpty)
        XCTAssertEqual(store.string(forKey: FoilTheme.key), "brushed")
    }

    func testNativeSessionKeepsRequestAndStopControlThroughAppearanceChange() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        for theme in [FoilTheme.ink, .brushed] {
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
        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { view.layer.render(in: $0.cgContext) }
        let name = "native-\(theme.rawValue)-\(style == .light ? "light" : "dark")-\(recording ? "stop" : "ready")"
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        // Inspect the actual rendered button interior, clear of the symbol and metal rim.
        let point = CGPoint(x: mic.frame.minX + 14, y: mic.frame.midY)
        let pixel = try rgb(in: image, at: point)
        let symbol = try rgb(in: image, at: mic.center)
        XCTAssertGreaterThan(abs(Int(symbol.green) - Int(pixel.green)), 150, "Missing rendered symbol in \(name)")
        if recording {
            XCTAssertGreaterThan(pixel.red, 150, name)
            XCTAssertLessThan(pixel.green, 75, name)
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
        keyboard.applyTheme(.brushed)
        XCTAssertNotNil((keyboard.face.layer as? CAGradientLayer)?.colors)
        window.traitOverrides.accessibilityContrast = .high
        window.layoutIfNeeded()
        XCTAssertEqual(keyboard.view.traitCollection.accessibilityContrast, .high)
        XCTAssertEqual(keyboard.theme, .brushed)
        XCTAssertNil((keyboard.face.layer as? CAGradientLayer)?.colors)
        XCTAssertNil(keyboard.mic.backgroundImage(for: .normal))
        XCTAssertGreaterThanOrEqual(keyboard.typeButton.layer.borderWidth, 1.5)
    }
}
