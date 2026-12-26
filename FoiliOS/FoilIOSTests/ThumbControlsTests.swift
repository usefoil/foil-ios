import XCTest
@testable import FoilIOS

@MainActor
final class ThumbControlsTests: XCTestCase {
    private func choose(_ index: Int, on keyboard: TestKeyboard) throws {
        keyboard.thumb.options.sendActions(for: .touchUpInside)
        let picker = try XCTUnwrap(keyboard.thumb.panel.subviews.compactMap { $0 as? UIScrollView }
            .flatMap(\.subviews).compactMap { $0 as? UIStackView }
            .flatMap(\.arrangedSubviews).compactMap { $0 as? UISegmentedControl }.first)
        XCTAssertEqual(picker.titleForSegment(at: 1), "Balanced")
        XCTAssertEqual(picker.selectedSegmentIndex, keyboard.thumb.balanced ? 1 : 0)
        picker.selectedSegmentIndex = index
        picker.sendActions(for: .valueChanged)
        XCTAssertTrue(keyboard.thumb.panel.isHidden)
        keyboard.view.layoutIfNeeded()
    }

    func testBalancedChoicePersistsAndKeepsThumbSideAndRecentResults() throws {
        let suite = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let keyboard = TestKeyboard()
        keyboard.thumb.preferences = prefs
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        keyboard.view.frame = CGRect(x: 0, y: 0, width: 414, height: 240)
        keyboard.refresh()
        keyboard.view.layoutIfNeeded()
        XCTAssertTrue(keyboard.thumb.balanced)
        XCTAssertEqual(keyboard.mic.frame.midX, 207, accuracy: 1)
        XCTAssertNil(prefs.object(forKey: ThumbControls.balancedKey))
        prefs.set(true, forKey: ThumbControls.handKey)
        try choose(0, on: keyboard)
        XCTAssertEqual(keyboard.mic.frame.midX, 66, accuracy: 1)
        keyboard.deliverTranscript("Sample")
        var copied = ""
        keyboard.thumb.clipboard = { copied = $0 }
        try choose(1, on: keyboard)
        XCTAssertEqual(keyboard.mic.frame.midX, 207, accuracy: 1)
        XCTAssertTrue(keyboard.thumb.copy.isEnabled)
        keyboard.thumb.copy.sendActions(for: .touchUpInside)
        XCTAssertEqual(copied, "Sample")
        XCTAssertEqual(keyboard.insertions, ["Sample"])
        let next = TestKeyboard()
        next.thumb.preferences = prefs
        next.loadViewIfNeeded()
        XCTAssertTrue(next.thumb.balanced)
        XCTAssertTrue(next.thumb.results.isEmpty)
        try choose(0, on: keyboard)
        XCTAssertTrue(keyboard.thumb.left)
        XCTAssertEqual(keyboard.mic.frame.midX, 66, accuracy: 1)
        XCTAssertEqual(keyboard.thumb.results, ["Sample"])
        XCTAssertEqual(prefs.object(forKey: ThumbControls.balancedKey) as? Bool, false)
        next.restoreLayout()
        XCTAssertFalse(next.thumb.balanced)
        XCTAssertTrue(next.thumb.left)
    }

    func testBalancedMicAndSideActionsRemainSeparateWhileRecording() throws {
        let channel = KeyboardMicChannel()
        channel.close()
        defer { channel.close() }
        FoilKeyboardBridge().reset()
        var state = KeyboardMicChannel.Status(session: UUID(), expires: Date().addingTimeInterval(300),
                                              usesGroq: false, usesMac: true)
        try channel.publish(state)
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        keyboard.applyLayout(balanced: true, left: false)
        keyboard.deliverTranscript("Sample")
        keyboard.refresh()
        for width in [320, 375, 414, 430] {
            keyboard.view.frame = CGRect(x: 0, y: 0, width: CGFloat(width), height: 240)
            keyboard.view.layoutIfNeeded()
            let mic = keyboard.mic
            XCTAssertEqual(mic.frame.midX, CGFloat(width) / 2, accuracy: 1)
            XCTAssertEqual(mic.bounds.width, 86)
            XCTAssertTrue(keyboard.view.hitTest(mic.center, with: nil) === mic)
            for button in [keyboard.thumb.recent, keyboard.thumb.copy] {
                let frame = button.convert(button.bounds, to: keyboard.view)
                XCTAssertFalse(frame.intersects(mic.frame))
                XCTAssertTrue(keyboard.view.bounds.contains(frame))
                XCTAssertEqual(frame.midX < mic.frame.midX, button === keyboard.thumb.recent)
                XCTAssertTrue(keyboard.view.hitTest(CGPoint(x: frame.midX, y: frame.midY), with: nil) === button)
            }
        }
        let frame = keyboard.mic.frame
        keyboard.mic.sendActions(for: .touchUpInside)
        state.request = try XCTUnwrap(channel.command()).request
        state.phase = .recording
        state.level = 9
        state.recordingDeadline = Date().addingTimeInterval(KeyboardMicChannel.clipLimit - 6)
        try channel.publish(state)
        keyboard.refresh()
        keyboard.view.layoutIfNeeded()
        XCTAssertEqual(keyboard.mic.frame, frame)
        XCTAssertTrue(keyboard.thumb.options.isHidden)
        XCTAssertTrue(keyboard.thumb.shortcuts.isHidden)
        XCTAssertFalse(keyboard.thumb.elapsed.isHidden)
        XCTAssertFalse(keyboard.clear.isHidden)
        XCTAssertFalse(keyboard.meter.isHidden)
        for bar in keyboard.meter.subviews {
            XCTAssertFalse(bar.convert(bar.bounds, to: keyboard.view).intersects(frame))
        }
        keyboard.mic.sendActions(for: .touchUpInside)
        XCTAssertEqual(channel.command()?.action, .stop)
    }

    func testSafariPlaceholderResizeRecoversOnlyBeforeDismissalCompletes() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap {
            $0 as? UIWindowScene
        }.first { $0.activationState == .foregroundActive })
        let window = UIWindow(windowScene: scene)
        for dismissed in [true, false] {
            let keyboard = TestKeyboard()
            window.addSubview(keyboard.view)
            defer {
                keyboard.viewWillDisappear(false)
                keyboard.viewDidDisappear(false)
                keyboard.view.removeFromSuperview()
            }
            keyboard.view.frame = CGRect(x: 0, y: 0, width: 414, height: 896)
            keyboard.viewWillAppear(false)
            keyboard.viewDidAppear(false)
            XCTAssertFalse(keyboard.typingKeys.isHidden)
            keyboard.thumb.remember("Temporary")
            keyboard.viewWillDisappear(false)
            XCTAssertTrue(keyboard.thumb.results.isEmpty)
            if dismissed { keyboard.viewDidDisappear(false) }

            // Access changes let us observe a fresh render without a live pairing.
            keyboard.allowed = true
            keyboard.viewDidLayoutSubviews()
            XCTAssertFalse(keyboard.typingKeys.isHidden)
            keyboard.view.frame.size.height = KeyboardViewController.inputHeight
            keyboard.viewDidLayoutSubviews()
            XCTAssertEqual(keyboard.typingKeys.isHidden, !dismissed)
            XCTAssertTrue(keyboard.thumb.results.isEmpty)
            XCTAssertNil(keyboard.directID)
        }
    }

    func testRecentsFollowOnlyDictationAndClearWhenHidden() throws {
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        keyboard.refresh()
        XCTAssertFalse(keyboard.thumb.copy.isEnabled)
        var copied = ""
        keyboard.thumb.clipboard = { copied = $0 }
        for i in 1...6 { keyboard.deliverTranscript("Test \(i)") }
        keyboard.deliver("typing")
        keyboard.refresh()
        XCTAssertEqual(keyboard.thumb.results.count, 5)
        keyboard.thumb.copy.sendActions(for: .touchUpInside)
        XCTAssertEqual(copied, "Test 6")
        XCTAssertEqual(keyboard.insertions.count, 7)
        keyboard.thumb.recent.sendActions(for: .touchUpInside)
        XCTAssertFalse(keyboard.thumb.panel.isHidden)
        XCTAssertFalse(keyboard.dictationView.isUserInteractionEnabled)
        XCTAssertTrue(keyboard.dictationView.accessibilityElementsHidden)
        keyboard.viewWillDisappear(false)
        XCTAssertTrue(keyboard.thumb.results.isEmpty)
        XCTAssertTrue(keyboard.thumb.panel.isHidden)
        keyboard.deliverTranscript("Another")
        keyboard.allowed = false
        keyboard.refresh()
        XCTAssertTrue(keyboard.thumb.results.isEmpty)
    }
}

extension ThumbControlsTests {
    func testHistorySearchStartsWithLettersAndRespectsManualSwitches() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let context = HistorySearchContext(defaults: defaults)
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        keyboard.bridge.reset()
        keyboard.channel.close()
        context.setActive(true)
        keyboard.prepareInputMode(returnKey: .search, context: context)
        keyboard.refresh()
        XCTAssertFalse(keyboard.typingKeys.isHidden)
        XCTAssertNil(keyboard.recorder)
        keyboard.typingKeys.switchMode?()
        keyboard.refresh()
        XCTAssertTrue(keyboard.typingKeys.isHidden)
        keyboard.prepareInputMode(returnKey: .search, context: context)
        XCTAssertTrue(keyboard.prefersTyping)
        keyboard.prepareInputMode(returnKey: .default, context: context)
        XCTAssertFalse(keyboard.prefersTyping)
        context.setActive(false)
        keyboard.prepareInputMode(returnKey: .search, context: context)
        XCTAssertFalse(keyboard.prefersTyping)
    }

    func testStaleSearchHintCannotChangeTheNextKeyboard() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)
        defer { defaults?.removePersistentDomain(forName: suite) }
        let context = HistorySearchContext(defaults: defaults)
        let start = Date()
        context.setActive(true, now: start)
        XCTAssertTrue(context.isActive(now: start.addingTimeInterval(60)))
        XCTAssertFalse(context.isActive(now: start.addingTimeInterval(90)))
        XCTAssertFalse(context.isActive(now: start.addingTimeInterval(-1)))
    }
}
