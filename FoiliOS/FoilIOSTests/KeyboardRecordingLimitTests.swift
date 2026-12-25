import AVFoundation
import XCTest
@testable import FoilIOS

@MainActor
final class KeyboardRecordingLimitTests: XCTestCase {
    private let bridge = FoilKeyboardBridge()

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
        let provider = TranscriptionController(client: KeyboardSessionStubProvider(), environment: ["GROQ_API_KEY": "fixture"])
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
}
