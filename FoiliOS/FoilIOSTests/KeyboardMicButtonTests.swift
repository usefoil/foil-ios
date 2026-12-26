import XCTest
@testable import FoilIOS

@MainActor
final class KeyboardMicButtonTests: XCTestCase {
    func testTypingWithoutFullAccessOrSession() throws {
        let keyboard = TestKeyboard()
        keyboard.allowed = false
        keyboard.loadViewIfNeeded()
        keyboard.refresh()
        XCTAssertFalse(keyboard.typingKeys.isHidden)
        XCTAssertTrue(keyboard.dictationView.isHidden)
        func key(_ name: String) throws {
            func find(_ view: UIView) -> UIButton? {
                if let button = view as? UIButton,
                   button.currentTitle == name || button.accessibilityLabel == name { return button }
                return view.subviews.compactMap(find).first
            }
            let button = try XCTUnwrap(find(keyboard.typingKeys))
            button.sendActions(for: .touchUpInside)
        }
        for name in ["Shift", "F", "o", "i", "l", "Space", "123", "2", "!", "Return"] {
            try key(name)
        }
        XCTAssertEqual(keyboard.insertions.joined(), "Foil 2!\n")
    }

    func testPairingRetryExpiresWithoutExtendingOriginalWindow() {
        let started = Date()
        let retry = PairingRetry(code: "test", started: started)
        XCTAssertFalse(retry.isFresh(at: started.addingTimeInterval(-1)))
        XCTAssertTrue(retry.isFresh(at: started.addingTimeInterval(119)))
        XCTAssertFalse(retry.isFresh(at: started.addingTimeInterval(120)))
    }

    func testDirectReplyIsSingleUseAndBoundToVisibleUnchangedField() throws {
        let bridge = FoilKeyboardBridge()
        defer { bridge.reset() }
        for change in ["none", "document", "selection", "dismissal", "revoked", "newer"] {
            bridge.reset()
            let keyboard = TestKeyboard()
            keyboard.allowed = true
            keyboard.history = temporaryHistory()
            let request = UUID(), document = UUID()
            keyboard.field = document
            keyboard.directID = request
            keyboard.directPhase = .sending
            keyboard.target = KeyboardInsertionTarget(request: request, document: document)
            switch change {
            case "document": keyboard.field = UUID()
            case "selection": keyboard.selectionWillChange(nil)
            case "dismissal": keyboard.viewWillDisappear(false)
            case "revoked": keyboard.allowed = false
            case "newer": bridge.complete(transcript: "Keep", dictationID: UUID())
            default: break
            }
            keyboard.finishDirect("Wrong", request: UUID())
            keyboard.finishDirect("Phrase", request: request)
            keyboard.finishDirect("Duplicate", request: request)
            XCTAssertEqual(keyboard.thumb.results, change == "none" ? ["Phrase"] : [], change)
            XCTAssertEqual(keyboard.insertions, change == "none" ? ["Phrase"] : [], change)
            let expected = ["document", "selection"].contains(change) ? "Phrase" : (change == "newer" ? "Keep" : nil)
            XCTAssertEqual(bridge.load().insertableTranscript(), expected, change)
            let saved = try keyboard.history.load().entries
            XCTAssertEqual(saved.map(\.text), ["dismissal", "revoked"].contains(change) ? [] : ["Phrase"], change)
        }
    }

    func testDismissalOnlyRetainsApprovedFinishedUploads() throws {
        let mac = try WiFiPairing(address: "192.168.1.9", port: 4321, key: Data(repeating: 2, count: 32))
        let pairing = FoilKeychainItem(service: "test.foil.dismissal", account: UUID().uuidString)
        try pairing.save(mac.code)
        defer { try? pairing.clear() }
        for state in ["sending", "recording", "revoked", "discard", "disabled"] {
            let keyboard = TestKeyboard()
            keyboard.channel.close()
            keyboard.allowed = state != "revoked"
            keyboard.history = temporaryHistory()
            keyboard.pairingStore = pairing
            keyboard.directMac = mac
            keyboard.directPhase = state == "recording" ? .recording : .sending
            keyboard.directID = UUID()
            keyboard.directAudio = Data("fixture".utf8)
            if state == "disabled" { try keyboard.history.configure(.init(keepFailures: false)) }
            if state == "discard" { keyboard.stopDirect() }
            keyboard.viewWillDisappear(false)
            let clips = try keyboard.history.load().clips
            XCTAssertEqual(clips.count, state == "sending" ? 1 : 0, state)
            if let clip = clips.first {
                XCTAssertEqual(try keyboard.history.audio(clip, mac: mac), Data("fixture".utf8))
            }
        }
    }

    func testSessionLinkRequiresFreshMatchingKeyboardTapAndCanOnlyBeUsedOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let channel = KeyboardMicChannel(directory: folder)
        let now = Date()
        let first = try channel.requestSession(manual: false, now: now)
        let latest = try channel.requestSession(manual: false, now: now)
        XCTAssertNil(channel.takeSessionRequest(url: first.url, now: now))
        XCTAssertNil(channel.takeSessionRequest(url: nil, now: now))
        XCTAssertEqual(channel.takeSessionRequest(url: latest.url, now: now), latest)
        XCTAssertNil(channel.takeSessionRequest(url: latest.url, now: now))
        let expired = try channel.requestSession(manual: false, now: now)
        XCTAssertNil(channel.takeSessionRequest(url: expired.url, now: now.addingTimeInterval(20)))
        let manual = try channel.requestSession(manual: true, now: now)
        XCTAssertNil(channel.takeSessionRequest(url: manual.url, now: now))
        XCTAssertEqual(channel.takeSessionRequest(url: nil, now: now), manual)
        XCTAssertNil(channel.takeSessionRequest(url: nil, now: now))
        XCTAssertNil(channel.command())
        XCTAssertNil(channel.current())
    }

    func testExpiredSessionReturnsToStartWithoutRecordingOrReplaying() throws {
        let keyboard = TestKeyboard()
        let channel = keyboard.channel
        channel.close()
        defer { channel.close() }
        FoilKeyboardBridge().reset()
        let old = KeyboardMicChannel.Status(session: UUID(), expires: .distantPast, usesGroq: false)
        try channel.publish(old)
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        keyboard.refresh()
        XCTAssertFalse(keyboard.dictationView.isHidden)
        XCTAssertNil(channel.command())
        let first = try XCTUnwrap(keyboard.prepareSession(manual: true))
        let next = try channel.requestSession(manual: true)
        channel.cancelSessionRequest(first)
        XCTAssertTrue(channel.isPending(next))
        XCTAssertFalse(channel.isPending(next, at: next.sent.addingTimeInterval(20)))
        XCTAssertNil(channel.takeSessionRequest(url: nil, now: next.sent.addingTimeInterval(20)))
        XCTAssertNil(channel.takeSessionRequest(url: nil))
        XCTAssertNil(channel.command())
    }

    func testUseAppRestoresSessionMicAndAllowsCancellation() throws {
        let channel = KeyboardMicChannel()
        channel.close()
        FoilKeyboardBridge().reset()
        defer { channel.close() }
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.loadViewIfNeeded()
        keyboard.thumb.panel.isHidden = false
        keyboard.directPhase = .ready
        keyboard.selectSession()
        XCTAssertTrue(keyboard.thumb.panel.isHidden)
        XCTAssertNil(keyboard.directID)
        XCTAssertNil(channel.command())
        #if !DEBUG && !FOIL_LOCAL_HANDOFF
        XCTAssertFalse(keyboard.mic.isHidden)
        XCTAssertTrue(keyboard.mic.isEnabled)
        XCTAssertEqual(keyboard.status.text, "Switch to Foil")
        keyboard.mic.sendActions(for: .touchUpInside)
        XCTAssertNil(channel.takeSessionRequest(url: nil))
        XCTAssertFalse(keyboard.mic.isHidden)
        #endif
    }

    func testKeyboardButtonRequiresAccessAndLiveAppThenRequestsStartAndStop() throws {
        let channel = KeyboardMicChannel()
        channel.close()
        defer { channel.close() }
        FoilKeyboardBridge().reset()
        let controller = TestKeyboard()
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 240)
        let mic = try XCTUnwrap(controller.dictationView.subviews.first {
            $0.accessibilityIdentifier == "foil-keyboard-start"
        } as? UIButton)
        controller.refresh()
        XCTAssertFalse(mic.isEnabled)
        XCTAssertNil(controller.prepareSession(manual: false))
        controller.allowed = true
        controller.refresh()
        #if DEBUG || FOIL_LOCAL_HANDOFF
        XCTAssertTrue(mic.isHidden)
        let link = try XCTUnwrap(controller.prepareSession(manual: false))
        XCTAssertEqual(channel.takeSessionRequest(url: link.url), link)
        #else
        XCTAssertTrue(controller.typingKeys.isHidden)
        XCTAssertFalse(controller.dictationView.isHidden)
        XCTAssertTrue(mic.isEnabled)
        XCTAssertNil(controller.prepareSession(manual: false))
        XCTAssertNil(channel.takeSessionRequest(url: nil))
        mic.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.status.text, "Switch to Foil")
        XCTAssertNil(channel.command())
        mic.sendActions(for: .touchUpInside)
        XCTAssertNil(channel.takeSessionRequest(url: nil))
        mic.sendActions(for: .touchUpInside)
        controller.typeButton.sendActions(for: .touchUpInside)
        XCTAssertFalse(controller.typingKeys.isHidden)
        XCTAssertNil(channel.takeSessionRequest(url: nil))
        controller.typingKeys.switchMode?()
        XCTAssertTrue(controller.typingKeys.isHidden)
        mic.sendActions(for: .touchUpInside)
        XCTAssertTrue(try XCTUnwrap(channel.takeSessionRequest(url: nil)).manual)
        XCTAssertNil(channel.takeSessionRequest(url: nil))
        #endif
        XCTAssertNil(channel.command())
        FoilKeyboardBridge().complete(transcript: "Pending", dictationID: UUID())
        XCTAssertNil(controller.prepareSession(manual: true))
        FoilKeyboardBridge().reset()
        var status = KeyboardMicChannel.Status(session: UUID(), expires: Date().addingTimeInterval(300), usesGroq: false)
        try channel.publish(status)
        controller.refresh()
        XCTAssertTrue(mic.isEnabled)
        XCTAssertFalse(mic.isHidden)
        XCTAssertNil(controller.prepareSession(manual: false))
        capture(controller, "ready")
        for left in [true, false] {
            controller.applyLayout(balanced: false, left: left)
            controller.view.layoutIfNeeded()
            let hit = controller.view.hitTest(mic.center, with: nil)
            XCTAssertTrue(hit === mic)
            XCTAssertFalse(mic.frame.intersects(controller.thumb.shortcuts.frame))
        }
        let startFrame = mic.frame
        XCTAssertEqual(mic.bounds.width, 80)
        XCTAssertEqual(abs(mic.frame.midX - 195), 129, accuracy: 1)
        mic.sendActions(for: .touchUpInside)
        let command = try XCTUnwrap(channel.command())
        XCTAssertEqual(command.action, .start)
        XCTAssertEqual(command.session, status.session)
        XCTAssertFalse(mic.isEnabled)
        status.request = command.request
        status.phase = .recording
        status.level = 9
        try channel.publish(status)
        controller.refresh()
        XCTAssertTrue(mic.isEnabled)
        capture(controller, "recording")
        XCTAssertEqual(startFrame, mic.frame)
        XCTAssertTrue(controller.thumb.shortcuts.isHidden)
        XCTAssertTrue(controller.thumb.keys.isHidden)
        XCTAssertFalse(controller.meter.isHidden)
        XCTAssertFalse(controller.meter.isUserInteractionEnabled)
        let discard = try XCTUnwrap(controller.dictationView.subviews.compactMap { $0 as? UIStackView }
            .flatMap(\.arrangedSubviews).first { $0.accessibilityIdentifier == "foil-keyboard-clear-latest" } as? UIButton)
        XCTAssertFalse(discard.isHidden)
        XCTAssertGreaterThanOrEqual(discard.bounds.width, 44)
        XCTAssertEqual(discard.currentTitle, "Discard")
        status.pauseDetected = true
        try channel.publish(status)
        controller.refresh()
        XCTAssertEqual(channel.command()?.action, .keepAlive)
        status.stopAfterPause = true
        try channel.publish(status)
        controller.refresh()
        XCTAssertEqual(channel.command()?.action, .stop)
        XCTAssertEqual(channel.command()?.request, command.request)
        XCTAssertFalse(mic.isEnabled)
        controller.refresh()
        XCTAssertEqual(channel.command()?.action, .stop)
    }

    func testDirectWatchdogAllowsTenMinutesAndShowsFinalCountdown() {
        let keyboard = TestKeyboard()
        keyboard.directPhase = .recording
        let start = Date()
        keyboard.directSince = start
        var title = "", hint = ""
        for elapsed in [66, 569, 570, 599] {
            XCTAssertTrue(keyboard.showDirectStatus(now: start.addingTimeInterval(Double(elapsed)), title: &title, hint: &hint))
            XCTAssertEqual(title, "Listening")
            if elapsed < 570 { XCTAssertFalse(hint.contains("Auto-stop")) }
            else { XCTAssertEqual(hint, "Auto-stop in \(600 - elapsed)s") }
        }
    }

    func testOnlyUnchangedFieldGetsAutomaticInsertion() throws {
        let bridge = FoilKeyboardBridge()
        let channel = KeyboardMicChannel()
        defer { channel.close(); bridge.reset() }
        for change in ["none", "selection", "document", "dismissal", "timed", "timed-selection", "timed-dismissal", "timed-document", "new-session"] {
            bridge.reset()
            var state = KeyboardMicChannel.Status(session: UUID(), expires: Date().addingTimeInterval(300), usesGroq: true)
            try channel.publish(state)
            let controller = TestKeyboard()
            controller.allowed = true
            controller.field = UUID()
            controller.loadViewIfNeeded()
            controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 240)
            controller.refresh()
            if change == "none" { capture(controller, "dictation") }
            let mic = try XCTUnwrap(controller.dictationView.subviews.first {
                $0.accessibilityIdentifier == "foil-keyboard-start"
            } as? UIButton)
            mic.sendActions(for: .touchUpInside)
            let command = try XCTUnwrap(channel.command())
            state.request = command.request
            state.phase = .recording
            try channel.publish(state)
            controller.refresh()
            let timed = change.hasPrefix("timed")
            if timed {
                state.recordingDeadline = Date().addingTimeInterval(20)
                try channel.publish(state)
                controller.refresh()
                XCTAssertEqual(controller.detail.text, "Auto-stop in 20s")
            } else {
                mic.sendActions(for: .touchUpInside)
                XCTAssertEqual(channel.command()?.action, .stop)
            }
            switch change {
            case "selection", "timed-selection": controller.selectionWillChange(nil)
            case "document", "timed-document": controller.field = UUID()
            case "dismissal", "timed-dismissal": controller.viewWillDisappear(false)
            default: break
            }
            bridge.complete(transcript: "Test", dictationID: command.request)
            state.phase = .ready
            if timed { channel.close() }
            else if change == "new-session" {
                try channel.publish(.init(session: UUID(), expires: .distantFuture, usesGroq: true))
            } else { try channel.publish(state) }
            controller.refresh()
            controller.refresh()
            XCTAssertEqual(controller.thumb.results, controller.insertions, change)
            XCTAssertEqual(controller.insertions, (change == "none" || change == "timed") ? ["Test"] : [], change)
            XCTAssertEqual(bridge.load().insertableTranscript(), (change == "none" || change == "timed") ? nil : "Test", change)
        }
    }

    private func capture(_ controller: TestKeyboard, _ name: String) {
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: controller.view.bounds).image { context in
            controller.view.layer.render(in: context.cgContext)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

// Host the actual controller without changing the simulator’s keyboard settings.
final class TestKeyboard: KeyboardViewController {
    var allowed = false
    var field: UUID?
    var insertions: [String] = []
    override var documentID: UUID? { field ?? super.documentID }
    override func deliver(_ text: String) { insertions.append(text) }
    override var hasFullAccess: Bool { allowed }
}
