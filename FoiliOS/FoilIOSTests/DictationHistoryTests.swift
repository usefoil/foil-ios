import XCTest
@testable import FoilIOS

extension XCTestCase {
    func temporaryHistory() -> DictationHistory {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return DictationHistory(directory: url)
    }
}

final class DictationHistoryTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1800000000)
    let audio = Data("synthetic audio".utf8)

    private func pairing(_ key: UInt8) throws -> WiFiPairing {
        try WiFiPairing(address: "192.168.1.9", port: 4242, key: Data(repeating: key, count: 32))
    }

    func testHistorySurvivesRelaunchAndKeyboardConsumptionAndRespectsRetention() throws {
        let keyboard = temporaryHistory()
        let app = DictationHistory(directory: keyboard.directory)
        let id = UUID()
        try keyboard.save("First", id: id, now: now)
        try app.save("Second", id: UUID(), now: now.addingTimeInterval(10))
        let bridge = FoilKeyboardBridge()
        bridge.complete(transcript: "First", dictationID: id)
        XCTAssertEqual(bridge.consumeTranscriptForInsertion(matching: id), "First")
        XCTAssertEqual(try app.load(now: now).entries.map(\.text), ["Second", "First"])
        try app.configure(.init(days: 1, keepFailures: false))
        let remaining = try keyboard.load(now: now.addingTimeInterval(86400)).entries
        XCTAssertEqual(remaining.map(\.text), ["Second"])
        try app.delete(XCTUnwrap(remaining.first).id)
        XCTAssertTrue(try keyboard.load(now: now).entries.isEmpty)
        XCTAssertFalse(try keyboard.retain(audio, id: UUID(), mac: pairing(1)))
    }

    func testClipExpiryWrongMacAndDiscardAcrossLaunches() throws {
        let keyboard = temporaryHistory()
        let app = DictationHistory(directory: keyboard.directory)
        let mac = try pairing(1)
        try keyboard.retain(audio, id: UUID(), mac: mac, now: now)
        let clip = try XCTUnwrap(app.load(now: now).clips.first)
        XCTAssertEqual(try app.audio(clip, mac: mac, now: now), audio)
        XCTAssertThrowsError(try app.audio(clip, mac: pairing(2), now: now))
        XCTAssertThrowsError(try app.audio(clip, mac: mac, now: clip.expires))
        XCTAssertTrue(try app.load(now: clip.expires).clips.isEmpty)
        XCTAssertThrowsError(try keyboard.audio(clip, mac: mac, now: now))
        XCTAssertTrue(try XCTUnwrap(app.directory).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    func testUnreadableEntryDoesNotHideValidTranscriptsOrPreventExpiry() throws {
        let store = temporaryHistory()
        try store.save("Intact", id: UUID(), now: now)
        let bad = try XCTUnwrap(store.directory).appending(path: UUID().uuidString + ".json")
        try Data("invalid".utf8).write(to: bad)
        try store.retain(audio, id: UUID(), mac: pairing(1), now: now)
        let contents = try store.load(now: now.addingTimeInterval(86400))
        XCTAssertTrue(contents.clips.isEmpty)
        XCTAssertEqual(contents.entries.map(\.text), ["Intact"])
        try store.clear(contents)
        XCTAssertFalse(FileManager.default.fileExists(atPath: bad.path))
    }

    func testInterruptedCommitDoesNotReplayAndDiscardIsScoped() throws {
        let store = temporaryHistory()
        let id = UUID()
        try store.retain(audio, id: id, mac: pairing(1))
        try store.retain(audio, id: UUID(), mac: pairing(1))
        try store.save("Recovered", id: id)
        let contents = try store.load()
        XCTAssertEqual(contents.clips.count, 1)
        let clip = try XCTUnwrap(contents.clips.first)
        XCTAssertNotEqual(clip.id, id)
        try store.discard(clip)
        XCTAssertEqual(try store.load().entries.map(\.text), ["Recovered"])
    }
}

extension DictationHistoryTests {
    func testRepeatedExpiryBoundariesAndIndefiniteRetention() throws {
        for days in [1, 7, 30, 0] {
            let store = temporaryHistory()
            try store.configure(.init(days: days))
            let cutoff = now.addingTimeInterval(Double(days == 0 ? 3650 : days) * 86400)
            try store.save("Exact", id: UUID(), now: now)
            try store.save("Older", id: UUID(), now: now.addingTimeInterval(-1))
            try store.save("Newer", id: UUID(), now: now.addingTimeInterval(1))
            let expected = days == 0 ? ["Newer", "Exact", "Older"] : ["Newer"]
            XCTAssertEqual(try store.load(now: cutoff).entries.map(\.text), expected)
            XCTAssertEqual(try store.load(now: now).entries.map(\.text), expected)
        }
    }

    func testConcurrentWritersKeepDistinctIDsAndExactText() async throws {
        let store = temporaryHistory()
        let ids = (0..<30).map { _ in UUID() }
        let text = String(repeating: "Café ☕️ 東京\n", count: 100)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for id in ids {
                group.addTask {
                    let writer = DictationHistory(directory: store.directory)
                    try writer.save(text, id: id)
                    _ = try writer.load()
                }
            }
            try await group.waitForAll()
        }
        for _ in 0..<10 {
            let entries = try DictationHistory(directory: store.directory).load().entries
            XCTAssertEqual(Set(entries.map(\.id)), Set(ids))
            XCTAssertEqual(entries.count, ids.count)
            XCTAssertTrue(entries.allSatisfy { $0.text.utf8.elementsEqual(text.utf8) })
        }
    }

    func testHistoryVolumeAndSearch() throws {
        let store = temporaryHistory()
        let count = 5000
        for i in 1...count {
            try store.save("Fixture \(i) résumé " + (i.isMultiple(of: 5) ? "Ferry" : "Trail"), id: UUID())
            guard [1, 25, 250, 1000, 5000].contains(i) else { continue }
            let clock = ContinuousClock()
            let start = clock.now
            let entries = try store.load().entries
            let loaded = clock.now
            let matches = entries.filter { $0.text.localizedCaseInsensitiveContains("ferry") }
            print("History \(i) read \(loaded - start) filter \(clock.now - loaded)")
            XCTAssertEqual(entries.count, i)
            XCTAssertEqual(matches.count, i / 5)
        }
    }
}

extension DictationHistoryTests {
    func testFullRecoveryKeepsOldestUntilExpiryAndClearDoesNotEraseNewWrites() throws {
        let store = temporaryHistory()
        let mac = try pairing(1)
        for _ in 0..<DictationHistory.maxClips {
            try store.retain(audio, id: UUID(), mac: mac, now: now)
        }
        XCTAssertThrowsError(try store.retain(audio, id: UUID(), mac: mac, now: now))
        try store.save("Old", id: UUID(), now: now)
        let snapshot = try store.load(now: now)
        try store.save("New", id: UUID(), now: now)
        try store.clear(snapshot)
        XCTAssertEqual(try store.load(now: now).entries.map(\.text), ["New"])
        XCTAssertEqual(try store.load(now: now).clips.count, DictationHistory.maxClips)
        let later = now.addingTimeInterval(86401)
        try store.retain(audio, id: UUID(), mac: mac, now: later)
        XCTAssertEqual(try store.load(now: later).clips.count, 1)
    }
}

extension DictationHistoryTests {
    @MainActor
    func testRepeatedRecoveryRejectsDuplicateSubmissionAndPreservesNewerResult() async throws {
        let store = temporaryHistory()
        let mac = try pairing(7)
        let key = FoilKeychainItem(service: "test.foil.history", account: UUID().uuidString)
        let keyboard = FoilKeychainItem(service: "test.foil.keyboard", account: UUID().uuidString)
        try key.save(mac.code)
        let bridge = FoilKeyboardBridge()
        defer { try? key.clear(); bridge.reset() }
        bridge.complete(transcript: "Other result")
        var uploads = 0
        var fail = true
        let provider = TranscriptionController(history: store, client: ForbiddenCloudProvider(),
                                               macStore: key, keyboardStore: keyboard, macRequest: { data, destination in
            XCTAssertEqual(destination, mac)
            XCTAssertEqual(data, self.audio)
            uploads += 1
            try await Task.sleep(for: .milliseconds(10))
            if fail { throw WiFiWireError.unavailable }
            return WiFiReply(state: .complete, text: "Recovered")
        })
        provider.useMac = true
        for index in 1...10 {
            let id = UUID()
            try store.retain(audio, id: id, mac: mac)
            let clip = try XCTUnwrap(store.load().clips.first)
            fail = true
            do {
                try await provider.retryMac(clip)
                XCTFail("Unexpected success")
            } catch WiFiWireError.unavailable {}
            XCTAssertEqual(try store.audio(clip, mac: mac), audio)
            fail = false
            let pending = Task { try await provider.retryMac(clip) }
            for _ in 0..<100 where !provider.retrying { await Task.yield() }
            XCTAssertTrue(provider.retrying)
            do {
                try await provider.retryMac(clip)
                XCTFail("Duplicate accepted")
            } catch WiFiWireError.invalidPairing {}
            try await pending.value
            XCTAssertEqual(try store.load().entries.count, index)
            XCTAssertTrue(try store.load().clips.isEmpty)
            XCTAssertEqual(uploads, 2 * index)
            XCTAssertEqual(bridge.load().insertableTranscript(), "Other result")
        }
    }
}

extension DictationHistoryTests {
    @MainActor
    func testAppRecordingSharesHistoryIDWithPendingKeyboardResult() async throws {
        let history = temporaryHistory()
        let key = FoilKeychainItem(service: "test.foil.history", account: UUID().uuidString)
        let keyboard = FoilKeychainItem(service: "test.foil.direct", account: UUID().uuidString)
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let bridge = FoilKeyboardBridge()
        defer { try? key.clear(); try? FileManager.default.removeItem(at: url); bridge.reset() }
        try key.save(pairing(3).code)
        try Data("fixture".utf8).write(to: url)
        let provider = TranscriptionController(history: history, client: KeyboardSessionStubProvider(),
            environment: ["GROQ_API_KEY": "fixture"], macStore: key, keyboardStore: keyboard,
            macRequest: { _, _ in WiFiReply(state: .complete, text: "Synthetic phrase") })
        for mac in [true, false] {
            provider.useMac = mac
            await provider.transcribeLatestRecording(url)
            let entry = try XCTUnwrap(history.load().entries.first)
            XCTAssertEqual(bridge.load().dictationID, entry.id)
            XCTAssertEqual(bridge.consumeTranscriptForInsertion(matching: entry.id), entry.text)
            try history.delete(entry.id)
        }
    }

    @MainActor
    func testDirectNoiseDoesNotPolluteHistoryOrReplacePendingText() throws {
        let keyboard = TestKeyboard()
        keyboard.allowed = true
        keyboard.history = temporaryHistory()
        let bridge = FoilKeyboardBridge()
        defer { bridge.reset() }
        bridge.complete(transcript: "Keep this")
        let request = UUID()
        keyboard.directID = request
        keyboard.directPhase = .sending
        keyboard.finishDirect(" ...?! ", request: request)
        XCTAssertTrue(try keyboard.history.load().entries.isEmpty)
        XCTAssertEqual(bridge.load().insertableTranscript(), "Keep this")
        XCTAssertTrue(keyboard.insertions.isEmpty)
    }
}

extension DictationHistoryTests {
    func testDamagedCommitPreservesOnlyRecoverableCopyUntilSuccessfulRetry() throws {
        let store = temporaryHistory()
        let mac = try pairing(2)
        let id = UUID()
        try store.retain(audio, id: id, mac: mac)
        let clip = try XCTUnwrap(store.load().clips.first)
        let dir = try XCTUnwrap(store.directory)
        let url = dir.appending(path: id.uuidString + ".json")
        try Data("incomplete".utf8).write(to: url)
        let damaged = try store.load()
        XCTAssertEqual(damaged.clips, [clip])
        XCTAssertEqual(try store.audio(clip, mac: mac), audio)
        try store.save("Recovered", id: id)
        try store.clear(damaged)
        XCTAssertThrowsError(try store.audio(clip, mac: mac))
        XCTAssertTrue(try store.load().clips.isEmpty)
        XCTAssertEqual(try store.load().entries.map(\.text), ["Recovered"])
    }

    func testMalformedRecordingTimestampDoesNotBreakValidRecordings() throws {
        let store = temporaryHistory()
        let mac = try pairing(5)
        try store.retain(audio, id: UUID(), mac: mac)
        let dir = try XCTUnwrap(store.directory)
        let malformed = dir.appending(path: UUID().uuidString + "_nan_invalid.clip")
        try audio.write(to: malformed)
        XCTAssertEqual(try store.load().clips.count, 1)
    }
}
