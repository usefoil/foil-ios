import AVFoundation
import XCTest
@testable import FoilIOS

@MainActor
final class KeyboardMicSessionTests: XCTestCase {
    private let bridge = FoilKeyboardBridge()

    func testRestartRemovesOnlyAbandonedKeyboardClips() throws {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: directory) }
        let stale = directory.appendingPathComponent("foil-mic-\(UUID()).m4a")
        let unrelated = directory.appendingPathComponent("foil-mic-other.m4a")
        for url in [stale, unrelated] { try Data("fixture".utf8).write(to: url) }
        KeyboardClip.purgeAbandonedClips(in: directory)
        XCTAssertFalse(files.fileExists(atPath: stale.path))
        XCTAssertTrue(files.fileExists(atPath: unrelated.path))
    }

    func testSyntheticAudioOnlyEncodesInsideClip() throws {
        let clip = KeyboardClip()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800))
        buffer.frameLength = 4800
        for i in 0..<4800 {
            buffer.floatChannelData![0][i] = 0.2 * sin(Float(i) * 0.04)
        }
        clip.append(buffer)
        XCTAssertEqual(clip.level, 0)
        XCTAssertThrowsError(try clip.close())
        try clip.open(format)
        for _ in 0..<10 { clip.append(buffer) }
        XCTAssertGreaterThan(clip.level, 8)
        let url = try clip.close()
        XCTAssertEqual(clip.level, 0)
        defer { try? FileManager.default.removeItem(at: url) }
        clip.append(buffer)
        let audio = try AVAudioFile(forReading: url)
        XCTAssertEqual(Double(audio.length) / audio.processingFormat.sampleRate, 1, accuracy: 0.07)
        XCTAssertThrowsError(try clip.close())
    }

    func testTenMinutesFitsPairedMacFrame() throws {
        let clip = KeyboardClip()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800))
        buffer.frameLength = 4800
        for i in 0..<4800 { buffer.floatChannelData![0][i] = Float.random(in: -0.3...0.3) }
        try clip.open(format)
        for _ in 0..<6000 { clip.append(buffer) }
        let url = try clip.close()
        defer { try? FileManager.default.removeItem(at: url) }
        let audio = try AVAudioFile(forReading: url)
        XCTAssertEqual(Double(audio.length) / audio.processingFormat.sampleRate, 600, accuracy: 0.1)
        let bytes = try Data(contentsOf: url)
        XCTAssertLessThanOrEqual(bytes.count, WiFiPipe.maxAudio)
        XCTAssertNoThrow(try WiFiActivityFrame.tag(bytes, request: UUID()))
    }

    func testLateStartSurvivesStandbyAndAutoTranscribesExactlyOnce() async throws {
        bridge.reset()
        let channel = KeyboardMicChannel()
        let input = SyntheticInput()
        let session = KeyboardMicSession(channel: channel, input: input)
        let provider = TranscriptionController(client: StubProvider(), environment: ["GROQ_API_KEY": "fixture"])
        let origin = Date().addingTimeInterval(-899)
        session.begin(provider: provider, pause: .manual, now: origin)
        defer { session.end(); bridge.reset() }
        let initial = try XCTUnwrap(session.status)
        XCTAssertEqual(initial.expires.timeIntervalSince(origin), 300, accuracy: 0.001)
        let start = initial.expires.addingTimeInterval(-1)
        let request = UUID()
        func send(_ action: KeyboardMicChannel.Command.Action, after seconds: Double) throws {
            let now = start.addingTimeInterval(seconds)
            try channel.send(.init(action: action, session: initial.session, request: request, sent: now))
            session.tick(now: now)
        }
        try send(.start, after: 0)
        let deadline = try XCTUnwrap(session.status?.recordingDeadline)
        XCTAssertEqual(deadline.timeIntervalSince(start), 600, accuracy: 0.001)
        XCTAssertNil(KeyboardMicChannel.warning(until: deadline, at: start.addingTimeInterval(569)))
        XCTAssertEqual(KeyboardMicChannel.warning(until: deadline, at: start.addingTimeInterval(570)), "Auto-stop in 30s")
        for elapsed in [1, 91, 301, 570, 599] {
            try send(.keepAlive, after: Double(elapsed))
            XCTAssertEqual(channel.current(at: start.addingTimeInterval(Double(elapsed)))?.phase, .recording)
        }
        session.tick(now: deadline)
        XCTAssertFalse(input.running)
        XCTAssertEqual(session.status?.phase, .processing)
        try send(.stop, after: 600.1)
        XCTAssertEqual(input.finishes, 1)
        for _ in 0..<100 where session.status?.phase == .processing {
            try await Task.sleep(for: .milliseconds(10))
        }
        session.tick()
        XCTAssertNil(session.status)
        XCTAssertEqual(bridge.consumeTranscriptForInsertion(matching: request), "Synthetic phrase")
        XCTAssertNil(bridge.consumeTranscriptForInsertion(matching: request))
        XCTAssertFalse(FileManager.default.fileExists(atPath: input.url.path))
    }

    func testCancelAndLostKeyboardAtDeadlineDoNotUpload() throws {
        for cancel in [true, false] {
            bridge.reset()
            let channel = KeyboardMicChannel()
            let input = SyntheticInput()
            let session = KeyboardMicSession(channel: channel, input: input)
            let provider = TranscriptionController(client: ForbiddenCloudProvider(), environment: ["GROQ_API_KEY": "fixture"])
            let start = Date()
            session.begin(provider: provider, now: start)
            defer { session.end(); bridge.reset() }
            let id = try XCTUnwrap(session.status?.session)
            let request = UUID()
            try channel.send(.init(action: .start, session: id, request: request, sent: start))
            session.tick(now: start)
            let deadline = start.addingTimeInterval(600)
            if cancel {
                try channel.send(.init(action: .cancel, session: id, request: request, sent: deadline))
            }
            session.tick(now: deadline)
            XCTAssertNotEqual(session.status?.phase, .processing)
            XCTAssertNil(bridge.load().transcript)
            XCTAssertFalse(FileManager.default.fileExists(atPath: input.url.path))
        }
    }

    func testMicTestDiscardsAudioAndRejectsRepeatedOrExpiredCommands() throws {
        bridge.reset()
        let input = SyntheticInput()
        let channel = KeyboardMicChannel()
        let session = KeyboardMicSession(channel: channel, input: input)
        session.begin(provider: nil)
        defer { session.end() }
        let state = try XCTUnwrap(channel.current())
        let request = UUID()
        try channel.send(.init(action: .start, session: UUID(), request: request))
        session.tick()
        try channel.send(.init(action: .start, session: state.session, request: request, sent: Date().addingTimeInterval(-3)))
        session.tick()
        XCTAssertEqual(input.starts, 0)
        XCTAssertNil(channel.current()?.level)
        input.level = 8
        try channel.send(.init(action: .start, session: state.session, request: request))
        session.tick()
        session.tick()
        XCTAssertEqual(input.starts, 1)
        XCTAssertEqual(channel.current()?.phase, .recording)
        XCTAssertEqual(channel.current()?.level, 8)
        input.level = 2
        session.tick()
        XCTAssertEqual(channel.current()?.level, 2)
        try channel.send(.init(action: .stop, session: state.session, request: UUID()))
        session.tick()
        XCTAssertEqual(channel.current()?.phase, .recording)
        try channel.send(.init(action: .stop, session: state.session, request: request))
        session.tick()
        XCTAssertEqual(channel.current()?.phase, .ready)
        XCTAssertNil(channel.current()?.level)
        XCTAssertFalse(FileManager.default.fileExists(atPath: input.url.path))
        XCTAssertNil(bridge.load().transcript)
        try channel.send(.init(action: .start, session: state.session, request: request))
        session.tick()
        XCTAssertEqual(input.starts, 1)
        XCTAssertNil(channel.current(at: Date().addingTimeInterval(4)))
        session.tick(now: state.expires)
        XCTAssertNil(channel.current())
        XCTAssertFalse(input.running)
    }

    func testLossOfKeyboardOrAudioEndsSession() throws {
        bridge.reset()
        let input = SyntheticInput()
        let channel = KeyboardMicChannel()
        let session = KeyboardMicSession(channel: channel, input: input)
        defer { session.end() }
        session.begin(provider: nil)
        let state = try XCTUnwrap(channel.current())
        try channel.send(.init(action: .start, session: state.session, request: UUID()))
        session.tick()
        session.tick(now: Date().addingTimeInterval(4))
        XCTAssertNil(channel.current())
        XCTAssertFalse(input.running)
        session.begin(provider: nil)
        input.running = false
        session.tick()
        XCTAssertNil(channel.current())
    }

    func testPermissionActionRequestsOnlyOnceAndRoutesDenialsToSettings() async {
        var prompts = 0
        let denied = await FoilMicrophoneSetupState.needsPrompt.requestIfNeeded {
            prompts += 1
            return false
        }
        XCTAssertEqual(denied, .blocked)
        XCTAssertTrue(denied.needsSettings)
        let unchanged = await denied.requestIfNeeded {
            prompts += 1
            return true
        }
        XCTAssertEqual(unchanged, .blocked)
        XCTAssertEqual(prompts, 1)
        XCTAssertTrue(FoilMicrophoneSetupState.unavailable.needsSettings)
        let allowed = await FoilMicrophoneSetupState.needsPrompt.requestIfNeeded { true }
        XCTAssertEqual(allowed, .allowed)
        XCTAssertFalse(allowed.needsSettings)
        let alreadyAllowed = await allowed.requestIfNeeded {
            XCTFail("Already authorized")
            return false
        }
        XCTAssertEqual(alreadyAllowed, .allowed)
    }

    func testPracticeCannotStartWithCloudOrMicTestRoute() async {
        let input = SyntheticInput()
        let session = KeyboardMicSession(input: input)
        let cloud = TranscriptionController(client: ForbiddenCloudProvider(), environment: ["GROQ_API_KEY": "fixture"])
        await session.arm(provider: cloud, pause: .normal, practice: true)
        XCTAssertFalse(input.running)
        await session.arm(provider: nil, pause: .manual, practice: true)
        XCTAssertNil(session.status)
        XCTAssertFalse(input.running)
    }

    func testPracticeRejectsOldHealthAndMissingFullAccess() {
        let opened = Date()
        var health = FoilKeyboardHealthReport.initial
        health.fullAccessState = .enabled
        health.updatedAt = opened.addingTimeInterval(-1)
        XCTAssertFalse(PracticeDictation.checkedKeyboard(health, since: opened))
        health.updatedAt = opened.addingTimeInterval(1)
        health.fullAccessState = .disabled
        XCTAssertFalse(PracticeDictation.checkedKeyboard(health, since: opened))
        health.fullAccessState = .enabled
        XCTAssertTrue(PracticeDictation.checkedKeyboard(health, since: opened))
    }

    func testPracticeRequiresMatchedKeyboardReceiptAndExactlyOneFieldEdit() async throws {
        bridge.reset()
        let store = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        let mac = try WiFiPairing(address: "192.168.1.10", port: 50111, key: Data(repeating: 2, count: 32))
        try store.save(mac.code)
        let input = SyntheticInput()
        let channel = KeyboardMicChannel()
        let session = KeyboardMicSession(channel: channel, input: input)
        defer { session.end(); bridge.reset(); try? store.clear() }
        let provider = TranscriptionController(client: ForbiddenCloudProvider(), macStore: store, macRequest: { audio, saved in
            XCTAssertEqual(saved, mac)
            XCTAssertEqual(audio, Data("fixture".utf8))
            return WiFiReply(state: .complete, text: "Real practice flow")
        })
        provider.useMac = true
        session.begin(provider: provider, practice: true)
        let id = try XCTUnwrap(channel.current()?.session)
        let request = UUID()
        for action in [KeyboardMicChannel.Command.Action.start, .stop] {
            try channel.send(.init(action: action, session: id, request: request))
            session.tick()
        }
        for _ in 0..<100 where session.status?.phase == .processing {
            try await Task.sleep(for: .milliseconds(10))
        }
        let proof = try XCTUnwrap(session.practiceResult)
        XCTAssertEqual(proof.request, request)
        let text = "Real practice flow"
        XCTAssertFalse(proof.matches(field: text, receipt: bridge.storageReport()))
        XCTAssertEqual(bridge.consumeTranscriptForInsertion(matching: request), text)
        var receipt = bridge.storageReport()
        XCTAssertFalse(proof.matches(field: "", receipt: receipt))
        XCTAssertFalse(proof.matches(field: text + text, receipt: receipt))
        XCTAssertFalse(proof.matches(field: "Typed by hand", receipt: receipt))
        XCTAssertTrue(proof.matches(field: text, receipt: receipt))
        receipt.consumedDictationID = UUID()
        XCTAssertFalse(proof.matches(field: text, receipt: receipt))
        session.finishPractice()
        XCTAssertNil(session.practiceResult)
        XCTAssertEqual(session.status?.phase, .ready)
        XCTAssertFalse(FileManager.default.fileExists(atPath: input.url.path))
    }

    func testForegroundReconnectChecksOnlyAndNeverReplaysFailedClip() async throws {
        bridge.reset()
        let store = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        let saved = try WiFiPairing(address: "192.168.1.25", port: 49222, key: Data(repeating: 7, count: 32))
        try store.save(saved.code)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("fixture".utf8).write(to: url)
        defer { try? store.clear(); try? FileManager.default.removeItem(at: url); bridge.reset() }
        var online = false
        var uploads = 0
        var checks = 0
        let provider = TranscriptionController(client: ForbiddenCloudProvider(), macStore: store, macRequest: { audio, target in
            XCTAssertEqual(target, saved)
            if audio.isEmpty { checks += 1 } else { uploads += 1 }
            guard online else { throw WiFiWireError.unavailable }
            return .init(state: .ready, modelName: "Fixture")
        })
        provider.useMac = true
        await provider.transcribeLatestRecording(url, dictationID: UUID())
        XCTAssertEqual(provider.macRetryURL, url)
        var delays: [Duration] = []
        await provider.monitorMac { delay in
            delays.append(delay)
            if online { throw CancellationError() }
            online = true
        }
        XCTAssertEqual(delays, [.seconds(5), .seconds(30)])
        XCTAssertEqual(checks, 2)
        XCTAssertEqual(uploads, 1)
        XCTAssertNotNil(provider.lastMacCheck)
        XCTAssertEqual(provider.verifiedMac?.model, "Fixture")
        XCTAssertTrue(provider.canRetryOnMac)
        XCTAssertEqual(provider.macRetryURL, url)
        try provider.forgetMac()
        XCTAssertFalse(provider.canRetryOnMac)
        await provider.retryMac()
        XCTAssertEqual(uploads, 1)
        provider.discardRetry()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testMacCheckDoesNotConfuseSavedWithReady() async throws {
        let store = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        defer { try? store.clear() }
        let mac = try WiFiPairing(address: "192.168.1.10", port: 50112, key: Data(repeating: 1, count: 32))
        try store.save(mac.code)
        var reply = try JSONDecoder().decode(WiFiReply.self, from: Data(#"{"state":"ready"}"#.utf8))
        let provider = TranscriptionController(client: ForbiddenCloudProvider(), macStore: store, macRequest: { audio, target in
            XCTAssertTrue(audio.isEmpty)
            XCTAssertEqual(target, mac)
            return reply
        })
        XCTAssertNil(provider.verifiedMac)
        try await provider.verifyMac()
        XCTAssertEqual(provider.verifiedMac?.model, "Local Whisper")
        reply = .init(state: .ready, computerName: "Studio", modelName: "Medium English")
        try await provider.verifyMac()
        XCTAssertEqual(provider.verifiedMac?.summary, "Studio · Medium English")
        reply = .init(state: .unavailable)
        do { try await provider.verifyMac(); XCTFail("Offline check passed") }
        catch WiFiWireError.unavailable {}
        XCTAssertNil(provider.verifiedMac)
        XCTAssertTrue(provider.connectionFailed)
        XCTAssertEqual(provider.mac, mac)
        XCTAssertEqual(store.load(), mac.code)
        XCTAssertFalse(provider.checkingMac)
    }

    func testStopReturnsOnlyMatchingTranscriptOnce() async throws {
        bridge.reset()
        let channel = KeyboardMicChannel()
        let input = SyntheticInput()
        let session = KeyboardMicSession(channel: channel, input: input)
        let provider = TranscriptionController(client: StubProvider(), environment: ["GROQ_API_KEY": "fixture"])
        session.begin(provider: provider)
        defer { session.end(); bridge.reset() }
        let state = try XCTUnwrap(channel.current())
        let target = KeyboardInsertionTarget(request: UUID(), document: UUID())
        try channel.send(.init(action: .start, session: state.session, request: target.request))
        session.tick()
        try channel.send(.init(action: .stop, session: state.session, request: target.request))
        session.tick()
        XCTAssertEqual(channel.current()?.phase, .processing)
        for _ in 0..<100 where session.status?.phase == .processing {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(channel.current()?.phase, .ready)
        XCTAssertFalse(FileManager.default.fileExists(atPath: input.url.path))
        let snapshot = bridge.load()
        XCTAssertFalse(target.matches(snapshot, document: UUID()))
        XCTAssertTrue(target.matches(snapshot, document: target.document))
        XCTAssertNil(bridge.consumeTranscriptForInsertion(matching: UUID()))
        XCTAssertEqual(bridge.consumeTranscriptForInsertion(matching: target.request), "Synthetic phrase")
        XCTAssertNil(bridge.consumeTranscriptForInsertion(matching: target.request))
    }
}

@MainActor
final class SyntheticInput: KeyboardAudioInput {
    var level: UInt8 = 0
    var running = false
    var pauseDetected = false
    var starts = 0
    var finishes = 0
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    func activate() { running = true }
    private(set) var selectedPause: DictationPause?
    func start(pause: DictationPause) { selectedPause = pause; starts += 1 }
    func finish() throws -> URL {
        finishes += 1
        try Data("fixture".utf8).write(to: url)
        return url
    }
    func deactivate() { running = false }
}

private struct StubProvider: FoilTranscriptionProviding {
    func transcribe(audioFileURL: URL, apiKey: String) async throws -> String {
        XCTAssertEqual(try Data(contentsOf: audioFileURL), Data("fixture".utf8))
        return "Synthetic phrase"
    }
}

struct ForbiddenCloudProvider: FoilTranscriptionProviding {
    func transcribe(audioFileURL: URL, apiKey: String) async throws -> String {
        XCTFail("Mac route called a cloud provider")
        return "Unexpected"
    }
}
