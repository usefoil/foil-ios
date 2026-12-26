import XCTest
@testable import FoilIOS

@MainActor
final class KeyboardMacPairingTests: XCTestCase {
    private let bridge = FoilKeyboardBridge()

    func testMacHomeShowsOnlyNextRequiredAction() {
        typealias Stage = MacSetupStage
        func stage(_ paired: Bool, _ connected: Bool, _ mic: FoilMicrophoneSetupState,
                   _ direct: Bool, _ access: FoilKeyboardFullAccessState, editing: Bool = false) -> Stage {
            .resolve(paired: paired, connected: connected, microphone: mic, direct: direct,
                     editing: editing, access: access)
        }
        XCTAssertEqual(stage(false, false, .needsPrompt, false, .unverified), .pair)
        XCTAssertEqual(stage(true, false, .allowed, true, .enabled), .reconnect)
        XCTAssertEqual(stage(true, true, .needsPrompt, false, .unverified), .permission)
        XCTAssertEqual(stage(true, true, .blocked, true, .enabled), .permission)
        XCTAssertEqual(stage(true, true, .allowed, false, .enabled), .permission)
        XCTAssertEqual(stage(true, true, .allowed, true, .unverified), .keyboard)
        XCTAssertEqual(stage(true, true, .allowed, true, .disabled), .keyboard)
        XCTAssertEqual(stage(true, true, .allowed, true, .enabled), .dictate)
        XCTAssertEqual(stage(true, false, .allowed, true, .enabled, editing: true), .dictate)
        XCTAssertEqual(stage(false, false, .allowed, true, .enabled, editing: true), .pair)
    }

    func testDirectPracticeRequiresNewReceiptAndMatchingFieldLength() {
        let opened = Date()
        let request = UUID()
        var receipt = FoilKeyboardStorageReport.initial
        receipt.operation = "insert"
        receipt.insertedCharacterCount = 5
        receipt.consumedPhase = .complete
        receipt.consumedDictationID = request
        receipt.consumedHadInsertableTranscript = true
        receipt.canonicalWriteSucceeded = true
        receipt.canonicalVerificationPhase = .idle
        receipt.canonicalVerificationHasTranscript = false
        receipt.updatedAt = opened.addingTimeInterval(1)
        func inserted(_ field: String, previous: UUID? = nil) -> Bool {
            PracticeDictation.hasNewInsertion(field: field, receipt: receipt, since: opened, previous: previous)
        }
        XCTAssertTrue(inserted("Hello"))
        XCTAssertFalse(inserted("Hello", previous: request))
        XCTAssertFalse(inserted(""))
        XCTAssertFalse(inserted("HelloHello"))
        receipt.updatedAt = opened
        XCTAssertFalse(inserted("Hello"))
        receipt.updatedAt = opened.addingTimeInterval(3)
        receipt.canonicalVerificationHasTranscript = true
        XCTAssertFalse(inserted("Hello"))
    }

    func testQRScannerRecognizesOnlyRealInvitationsAndExplainsDemo() throws {
        typealias Scan = MacInvitationScanner.ScanResult
        let endpoint = try WiFiPairing(address: "192.168.1.2", port: 50000, key: Data(repeating: 5, count: 32))
        let invitation = WiFiInvitation(endpoint: endpoint).code
        XCTAssertEqual(Scan(invitation), .invitation(invitation))
        XCTAssertEqual(Scan(#"{"protocol":"foil.localBridge","version":1}"#), .demo)
        XCTAssertEqual(Scan(endpoint.code), .unrecognized)
        XCTAssertEqual(Scan("other"), .unrecognized)
        XCTAssertEqual(Scan(nil), .unrecognized)
    }

    func testKeyboardMacAccessIsExplicitAndClearsOnRouteChangeAndForget() throws {
        let store = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        let direct = FoilKeychainItem(service: "test.foil.direct", account: UUID().uuidString,
                                      accessGroup: FoilIOSConstants.appGroupIdentifier)
        defer { try? store.clear(); try? direct.clear() }
        let pair = try WiFiPairing(address: "192.168.1.8", port: 2177, key: Data(repeating: 4, count: 32))
        try store.save(pair.code)
        let controller = TranscriptionController(macStore: store, keyboardStore: direct)
        XCTAssertFalse(controller.directEnabled)
        controller.setDirectEnabled(true)
        XCTAssertNil(direct.load())
        controller.useMac = true
        controller.setDirectEnabled(true)
        XCTAssertTrue(controller.directEnabled)
        XCTAssertTrue(direct.load() == pair.code)
        XCTAssertTrue(TranscriptionController(macStore: store, keyboardStore: direct).directEnabled)
        controller.useMac = false
        XCTAssertNil(direct.load())
        XCTAssertTrue(store.load() == pair.code)
        controller.useMac = true
        controller.setDirectEnabled(true)
        try controller.forgetMac()
        XCTAssertNil(direct.load())
        XCTAssertNil(store.load())
    }

    func testUpgradeDoesNotShareAMacWithoutConsentOrReuseAnotherMacsApproval() throws {
        let app = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        let keyboard = FoilKeychainItem(service: "test.foil.direct", account: UUID().uuidString,
                                         accessGroup: FoilIOSConstants.appGroupIdentifier)
        defer { try? app.clear(); try? keyboard.clear() }
        let pair = try WiFiPairing(address: "192.168.1.8", port: 2177, key: Data(repeating: 4, count: 32))
        let old = try WiFiPairing(address: "192.168.1.7", port: 2177, key: Data(repeating: 5, count: 32))
        try app.save(pair.code)
        for previous in [nil, old.code] {
            if let previous { try keyboard.save(previous) }
            let controller = TranscriptionController(macStore: app, keyboardStore: keyboard)
            controller.useMac = true
            XCTAssertFalse(controller.directEnabled)
            XCTAssertNil(keyboard.load())
            XCTAssertTrue(app.load() == pair.code)
        }
        let controller = TranscriptionController(macStore: app, keyboardStore: keyboard)
        controller.useMac = true
        controller.setDirectEnabled(true)
        XCTAssertTrue(keyboard.load() == pair.code)
        controller.setDirectEnabled(false)
        let reopened = TranscriptionController(macStore: app, keyboardStore: keyboard)
        reopened.useMac = true
        XCTAssertFalse(reopened.directEnabled)
        XCTAssertNil(keyboard.load())
        XCTAssertTrue(reopened.mac == pair)
    }

    func testDeniedOrInvalidInvitationDoesNotReplaceApprovedMac() async throws {
        let store = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        defer { try? store.clear() }
        let approved = try WiFiPairing(address: "192.168.1.2", port: 1234, key: Data(repeating: 4, count: 32))
        let invite = WiFiInvitation(endpoint: try WiFiPairing(address: "192.168.1.3", port: 1235, key: Data(repeating: 3, count: 32)))
        try store.save(approved.code)
        let controller = TranscriptionController(
            client: ForbiddenCloudProvider(), macStore: store,
            macJoin: { _, _ in throw WiFiWireError.denied },
            macRequest: { _, _ in XCTFail("Contacted a transcription endpoint without approval"); throw WiFiWireError.unavailable }
        )
        let request = WiFiJoin(name: "Test phone")
        do {
            try await controller.pairMac(code: approved.code, request: request)
            XCTFail("A saved credential was accepted as a QR invitation")
        } catch WiFiWireError.invalidPairing {}
        do {
            try await controller.pairMac(code: invite.code, request: request)
            XCTFail("Denial was ignored")
        } catch WiFiWireError.denied {}
        XCTAssertEqual(controller.mac, approved)
        XCTAssertEqual(store.load(), approved.code)
    }

    func testPairOnlyAfterSuccessfulCheckAndRetryPreservesNewerKeyboardResult() async throws {
        bridge.reset()
        let store = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        let pairing = try WiFiPairing(address: "192.168.1.2", port: 1234, key: Data(repeating: 7, count: 32))
        let invite = WiFiInvitation(endpoint: try WiFiPairing(address: "192.168.1.2", port: 1235, key: Data(repeating: 6, count: 32)))
        let join = WiFiJoin(name: "Test phone")
        var online = false
        let history = temporaryHistory()
        let provider = TranscriptionController(
            history: history, client: ForbiddenCloudProvider(), environment: ["GROQ_API_KEY": "fixture"], macStore: store,
            macJoin: { invitation, request in
                XCTAssertEqual(invitation, invite)
                XCTAssertEqual(request, join)
                return pairing
            }
        ) { audio, saved in
            XCTAssertEqual(pairing, saved)
            guard online else { throw WiFiWireError.unavailable }
            if audio.isEmpty { return WiFiReply(state: .ready) }
            XCTAssertEqual(audio, Data("fixture".utf8))
            return WiFiReply(state: .complete, text: "Synthetic phrase")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            try? store.clear()
            try? FileManager.default.removeItem(at: url)
            bridge.reset()
        }
        provider.useMac = true
        do {
            try await provider.pairMac(code: invite.code, request: join)
            XCTFail("Saved an unverified pairing")
        } catch WiFiWireError.unavailable {}
        XCTAssertNil(store.load())
        online = true
        try await provider.pairMac(code: invite.code, request: join)
        XCTAssertEqual(TranscriptionController(macStore: store).mac, pairing)
        online = false
        try Data("fixture".utf8).write(to: url)
        await provider.transcribeLatestRecording(url, dictationID: UUID())
        let clip = try XCTUnwrap(history.load().clips.first)
        bridge.complete(transcript: "Newer result")
        let relaunched = TranscriptionController(history: DictationHistory(directory: history.directory),
                                                 client: ForbiddenCloudProvider(), macStore: store, macRequest: { audio, target in
            XCTAssertEqual(target, pairing)
            XCTAssertEqual(audio, Data("fixture".utf8))
            guard online else { throw WiFiWireError.unavailable }
            return WiFiReply(state: .complete, text: "Synthetic phrase")
        })
        relaunched.useMac = true
        do {
            try await relaunched.retryMac(clip)
            XCTFail("A failed retry must not consume the clip")
        } catch WiFiWireError.unavailable {}
        XCTAssertEqual(try history.load().clips, [clip])
        XCTAssertTrue(try history.load().entries.isEmpty)
        online = true
        try await relaunched.retryMac(clip)
        XCTAssertTrue(try history.load().clips.isEmpty)
        XCTAssertEqual(try history.load().entries.map(\.text), ["Synthetic phrase"])
        XCTAssertEqual(bridge.load().insertableTranscript(), "Newer result")
        try provider.forgetMac()
        XCTAssertNil(store.load())
    }

    func testMissingDestinationCannotSendToCloudOrSaveForAnotherMac() async throws {
        bridge.reset()
        let input = SyntheticInput()
        let channel = KeyboardMicChannel()
        let session = KeyboardMicSession(channel: channel, input: input)
        let provider = TranscriptionController(
            client: ForbiddenCloudProvider(), environment: ["GROQ_API_KEY": "fixture"],
            macStore: .init(service: "test.foil.wifi", account: UUID().uuidString)
        )
        provider.useMac = true
        defer { session.end(); bridge.reset() }
        await session.arm(provider: provider, pause: .normal)
        XCTAssertFalse(input.running)
        XCTAssertNil(session.status)
        // Simulate pairing loss after a successful preflight.
        session.begin(provider: provider)
        let state = try XCTUnwrap(channel.current())
        XCTAssertTrue(state.usesMac)
        XCTAssertFalse(state.usesGroq)
        let request = UUID()
        for action in [KeyboardMicChannel.Command.Action.start, .stop] {
            try channel.send(.init(action: action, session: state.session, request: request))
            session.tick()
        }
        for _ in 0..<100 where session.status != nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(input.running)
        XCTAssertNil(provider.savedFailure)
        XCTAssertNil(bridge.load().insertableTranscript())
        XCTAssertEqual(provider.status, "Mac unavailable")
        XCTAssertFalse(FileManager.default.fileExists(atPath: input.url.path))
    }
}
