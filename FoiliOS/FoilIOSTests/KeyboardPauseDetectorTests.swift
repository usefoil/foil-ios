import AVFoundation
import XCTest
@testable import FoilIOS

final class KeyboardPauseDetectorTests: XCTestCase {
    func testIsolatedImpulsesDoNotRestartTheFullPause() {
        for choice in [DictationPause.short, .normal, .long] {
            var detector = KeyboardPauseDetector(pause: choice)
            detector.observe(rms: 0.02, duration: 0.5)
            for _ in 0..<choice.rawValue {
                detector.observe(rms: 0.001, duration: 0.65)
                detector.observe(rms: 0.016, duration: 0.02)
                detector.observe(rms: 0.001, duration: 0.33)
            }
            detector.observe(rms: 0, duration: 0.02)
            XCTAssertTrue(detector.detected, choice.title)
        }
    }

    func testImpulseAtDeadlineDefersStopUntilItCanBeDistinguishedFromSpeech() {
        var detector = KeyboardPauseDetector(pause: .normal)
        detector.observe(rms: 0.02, duration: 0.5)
        detector.observe(rms: 0.0003, duration: 4.98)
        detector.observe(rms: 0.02, duration: 0.04)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0.0003, duration: 0.2)
        XCTAssertTrue(detector.detected)
    }

    func testResumedSyllablesStraddlingDeadlineRestartFullPause() {
        for level: Float in [0.02, 0.0028] {
            var detector = KeyboardPauseDetector(pause: .normal)
            detector.observe(rms: 0.02, duration: 0.5)
            detector.observe(rms: 0.0003, duration: 4.98)
            detector.observe(rms: level, duration: 0.04)
            detector.observe(rms: 0.0003, duration: 0.06)
            XCTAssertFalse(detector.detected)
            detector.observe(rms: level, duration: 0.06)
            detector.observe(rms: 0.0003, duration: 4.95)
            XCTAssertFalse(detector.detected)
            detector.observe(rms: 0.0003, duration: 0.06)
            XCTAssertTrue(detector.detected)
        }
    }

    func testFaintPhraseCanFinishDespiteBriefClicks() {
        var detector = KeyboardPauseDetector(pause: .normal)
        for _ in 0..<5 {
            detector.observe(rms: 0.0015, duration: 0.1)
            detector.observe(rms: 0.00035, duration: 0.08)
        }
        detector.observe(rms: 0.0003, duration: 2.5)
        detector.observe(rms: 0.012, duration: 0.04)
        detector.observe(rms: 0.0003, duration: 2.5)
        XCTAssertTrue(detector.detected)
    }

    func testPausePreferenceDefaultsAndValidation() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(DictationPause.read(from: defaults), .manual)
        XCTAssertNil(defaults.object(forKey: DictationPause.key))
        for choice in DictationPause.allCases {
            defaults.set(choice.rawValue, forKey: DictationPause.key)
            XCTAssertEqual(DictationPause.read(from: defaults), choice)
            XCTAssertEqual(defaults.object(forKey: DictationPause.key) as? Int, choice.rawValue)
        }
        defaults.set(-1, forKey: DictationPause.key)
        XCTAssertEqual(DictationPause.read(from: defaults), .manual)
    }

    #if targetEnvironment(simulator)
    @MainActor
    func testUnsetAndSavedAppGroupChoicesReachSessionWithoutAnOverride() throws {
        let store = try XCTUnwrap(DictationPause.store)
        let key = DictationPause.key
        let original = store.object(forKey: key)
        defer {
            if let original { store.set(original, forKey: key) }
            else { store.removeObject(forKey: key) }
        }
        for saved: Int? in [nil, 5, 10, 2, 0] {
            if let saved { store.set(saved, forKey: key) }
            else { store.removeObject(forKey: key) }
            let expected = saved ?? 0
            XCTAssertEqual(DictationPause.current.rawValue, expected)
            let channel = KeyboardMicChannel()
            let input = SyntheticInput()
            let session = KeyboardMicSession(channel: channel, input: input)
            session.begin(provider: nil)
            defer { session.end() }
            let state = try XCTUnwrap(channel.current())
            XCTAssertEqual(state.stopAfterPause, expected != 0)
            try channel.send(.init(action: .start, session: state.session, request: UUID()))
            session.tick()
            XCTAssertEqual(input.selectedPause?.rawValue, expected)
            XCTAssertEqual(store.object(forKey: key) as? Int, saved)
        }
    }
    #endif

    func testDefaultRecorderWaitsForTapAndLegacyAutomaticSessionRetainsItsDelay() {
        var detector = KeyboardPauseDetector()
        detector.observe(rms: 0.04, duration: 1)
        detector.observe(rms: 0, duration: 30)
        XCTAssertFalse(detector.detected)
        var state = KeyboardMicChannel.Status(session: UUID(), expires: Date(), usesGroq: false)
        XCTAssertEqual(state.effectivePause, .manual)
        XCTAssertEqual(state.finishHint, "Tap again to finish")
        state.stopAfterPause = true
        XCTAssertEqual(state.effectivePause, .normal)
        state.pause = .long
        XCTAssertEqual(state.effectivePause, .long)
    }

    func testResumedSpeechRestartsEveryPauseAndManualIgnoresSilence() {
        for choice in DictationPause.allCases {
            var detector = KeyboardPauseDetector(pause: choice)
            let seconds = choice == .manual ? 30 : Double(choice.rawValue)
            for _ in 0..<2 {
                detector.observe(rms: 0.04, duration: 0.5)
                detector.observe(rms: 0, duration: seconds - 0.05)
                XCTAssertFalse(detector.detected, choice.title)
            }
            detector.observe(rms: 0, duration: 0.06)
            XCTAssertEqual(detector.detected, choice != .manual, choice.title)
        }
    }

    @MainActor
    func testSessionPropagatesPauseAndSuppressesAutomaticStopInManual() throws {
        for choice in DictationPause.allCases {
            FoilKeyboardBridge().reset()
            let channel = KeyboardMicChannel()
            let input = SyntheticInput()
            let session = KeyboardMicSession(channel: channel, input: input)
            session.begin(provider: nil, pause: choice)
            defer { session.end() }
            let state = try XCTUnwrap(channel.current())
            XCTAssertEqual(state.pause, choice)
            XCTAssertEqual(state.finishHint, choice.hint)
            try channel.send(.init(action: .start, session: state.session, request: UUID()))
            input.pauseDetected = true
            session.tick()
            XCTAssertEqual(input.selectedPause, choice)
            XCTAssertEqual(channel.current()?.pauseDetected, choice != .manual)
        }
    }

    func testShortPeaksInsideLongInputBuffers() throws {
        // The physical phone delivered 100 ms buffers even with a 1024-frame tap.
        // Each contains 40 ms above the strong threshold, but averages below it.
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800))
        buffer.frameLength = 4800
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        let clip = KeyboardClip()
        try clip.open(format, pause: .normal)
        defer { if let url = try? clip.close() { try? FileManager.default.removeItem(at: url) } }
        for i in 0..<4800 { samples[i] = i < 1920 ? 0.0048 : 0.0023 }
        for _ in 0..<5 { clip.append(buffer) }
        for i in 0..<4800 { samples[i] = 0 }
        for _ in 0..<49 { clip.append(buffer) }
        XCTAssertFalse(clip.pauseDetected)
        for _ in 0..<2 { clip.append(buffer) }
        XCTAssertTrue(clip.pauseDetected)
    }

    func testPartialWindowsPreservePauseTimingAndChannelStride() throws {
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100,
                                                 channels: 2, interleaved: true))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024))
        buffer.frameLength = 1024
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        var detector = KeyboardPauseDetector(pause: .normal)
        func feed(_ level: Float, count: Int) {
            for i in 0..<1024 {
                samples[2 * i] = level
                samples[2 * i + 1] = 0.1
            }
            for _ in 0..<count { detector.observe(buffer) }
        }
        feed(0.02, count: 12)
        feed(0, count: 215) // 4.992 s
        XCTAssertFalse(detector.detected)
        feed(0, count: 1)  // 5.016 s, including each window's trailing 142 frames
        XCTAssertTrue(detector.detected)
    }

    func testPauseNeedsSustainedSoundAndResetsWhenSoundResumes() {
        var detector = KeyboardPauseDetector(pause: .normal)
        detector.observe(rms: 0, duration: 5)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0.4, duration: 0.05)
        detector.observe(rms: 0, duration: 5.2)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0.1, duration: 0.5)
        detector.observe(rms: 0.001, duration: 4.9)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0.1, duration: 0.1)
        detector.observe(rms: 0.001, duration: 4.9)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0, duration: 0.2)
        XCTAssertTrue(detector.detected)
        detector.observe(rms: 0.08, duration: 0.5)
        XCTAssertFalse(detector.detected)
    }

    func testQuietSyllablesAroundAStrongVowelCanFinishAPhrase() {
        var detector = KeyboardPauseDetector(pause: .normal)
        detector.observe(rms: 0.0003, duration: 1)
        detector.observe(rms: 0.0026, duration: 0.15)
        detector.observe(rms: 0.005, duration: 0.15)
        detector.observe(rms: 0.0024, duration: 0.15)
        detector.observe(rms: 0.0004, duration: 4.9)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0.0028, duration: 0.15)
        detector.observe(rms: 0.0003, duration: 4.9)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0.0003, duration: 0.2)
        XCTAssertTrue(detector.detected)
    }

    func testQuietPhraseNeedsSeveralSyllablesAndAFullPause() {
        var detector = KeyboardPauseDetector(pause: .normal)
        for _ in 0..<5 {
            detector.observe(rms: 0.0015, duration: 0.1)
            detector.observe(rms: 0.00035, duration: 0.08)
        }
        detector.observe(rms: 0.0003, duration: 4.8)
        XCTAssertFalse(detector.detected)
        detector.observe(rms: 0.0003, duration: 0.14)
        XCTAssertTrue(detector.detected)
        detector.observe(rms: 0.0013, duration: 0.03)
        XCTAssertFalse(detector.detected)
    }

    func testSteadyQuietNoiseAndRapidTapsDoNotStartAPause() {
        var detector = KeyboardPauseDetector(pause: .normal)
        for _ in 0..<100 { detector.observe(rms: 0.0015, duration: 0.02) }
        detector.observe(rms: 0.0003, duration: 5.2)
        XCTAssertFalse(detector.detected)
        for _ in 0..<24 {
            detector.observe(rms: 0.0018, duration: 0.02)
            detector.observe(rms: 0.0003, duration: 0.12)
        }
        detector.observe(rms: 0, duration: 5.1)
        XCTAssertFalse(detector.detected)
    }

    func testLowLevelSoundAndIsolatedClicksCannotArmAPause() {
        var detector = KeyboardPauseDetector(pause: .normal)
        for _ in 0..<3 {
            detector.observe(rms: 0.003, duration: 5.2)
            detector.observe(rms: 0.02, duration: 0.1)
            detector.observe(rms: 0.003, duration: 0.6)
        }
        detector.observe(rms: 0.0002, duration: 5.2)
        XCTAssertFalse(detector.detected)
    }

    func testQuietBackgroundDoesNotBlockAnOrdinaryPause() {
        var detector = KeyboardPauseDetector(pause: .normal)
        detector.observe(rms: 0.01, duration: 0.5)
        detector.observe(rms: 0.003, duration: 5.1)
        XCTAssertTrue(detector.detected)
    }

    func testSoftSpeechInSeparateBurstsCannotAccumulateAcrossSilence() {
        var detector = KeyboardPauseDetector(pause: .normal)
        for _ in 0..<3 {
            detector.observe(rms: 0.0026, duration: 0.1)
            detector.observe(rms: 0.006, duration: 0.14)
            detector.observe(rms: 0.0003, duration: 0.4)
        }
        detector.observe(rms: 0, duration: 5.2)
        XCTAssertFalse(detector.detected)
    }
}
