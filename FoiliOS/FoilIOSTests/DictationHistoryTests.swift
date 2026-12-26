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
