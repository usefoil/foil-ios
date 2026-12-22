import XCTest
@testable import FoilIOS

@MainActor
final class DictationTrailTests: XCTestCase {
    func testNewAndLegacyMacNegotiationAndRename() async throws {
        let store = FoilKeychainItem(service: "test.foil.wifi", account: UUID().uuidString)
        let pairing = try WiFiPairing(address: "192.168.1.10", port: 50111, key: Data(repeating: 2, count: 32))
        try store.save(pairing.code)
        let bridge = FoilKeyboardBridge()
        let audio = Data("fixture".utf8)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? store.clear(); bridge.reset(); try? FileManager.default.removeItem(at: url) }
        try audio.write(to: url)
        let signal = UUID()
        var frames: [Data] = []
        var modern = false
        let provider = TranscriptionController(macStore: store, macRequest: { data, mac in
            XCTAssertEqual(mac, pairing)
            frames.append(data)
            if data.isEmpty || data == WiFiActivityFrame.identify {
                if !modern { return WiFiReply(state: .ready) }
                return WiFiReply(state: .ready, phoneName: data.isEmpty ? "iPhone" : "Preview",
                                 phoneTag: "ABCDEF", activityVersion: 1, identificationRequest: data.isEmpty ? nil : signal)
            }
            return WiFiReply(state: .complete, text: "Private fixture speech")
        })
        provider.useMac = true
        try await provider.verifyMac()
        do { try await provider.verifyMac(identify: true); XCTFail("Sent identify to older Mac") } catch {}
        await provider.transcribeLatestRecording(url)
        XCTAssertEqual(frames, [Data(), audio])
        modern = true
        try await provider.verifyMac()
        try await provider.verifyMac(identify: true)
        XCTAssertEqual(provider.verifiedMac?.phoneName, "Preview")
        XCTAssertEqual(provider.verifiedMac?.phoneTag, "ABCDEF")
        XCTAssertEqual(frames.last, WiFiActivityFrame.identify)
        XCTAssertEqual(DictationTrail().entries.first?.request, signal)
        XCTAssertEqual(DictationTrail().entries.first?.stage, .identified)
        let request = UUID()
        await provider.transcribeLatestRecording(url, dictationID: request)
        let (id, bytes) = try WiFiActivityFrame.decode(XCTUnwrap(frames.last))
        XCTAssertEqual(id, request)
        XCTAssertEqual(bytes, audio)
        XCTAssertEqual(bridge.load().dictationID, request)
        XCTAssertEqual(DictationTrail().entries.filter { $0.request == id }.map(\.stage), [.received, .sending])
    }

    func testIndependentAppAndKeyboardRings() throws {
        let suite = "Foil.temporary." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let trail = DictationTrail(defaults: defaults)
        let id = UUID()
        trail.record(.insertion, id)
        for _ in 0..<35 { trail.record(.recording, UUID()) }
        XCTAssertEqual(trail.entries.count, 31)
        XCTAssertEqual(trail.entries.last?.request, id)
        trail.clear()
        XCTAssertTrue(trail.entries.isEmpty)
    }
}
