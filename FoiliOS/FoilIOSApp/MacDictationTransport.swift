import Foundation

/// Setup and dictation must use the same approved destination. A new transport
/// can implement these operations without changing the keyboard or audio engine.
@MainActor
protocol MacDictationTransport {
    func check(identify: Bool) async throws -> MacConnection
    func transcribe(_ audio: Data) async throws -> String
}

struct LocalMacTransport: MacDictationTransport {
    let mac: WiFiPairing
    let request: @MainActor (Data, WiFiPairing) async throws -> WiFiReply

    func check(identify: Bool) async throws -> MacConnection {
        let reply = try await request(identify ? WiFiActivityFrame.identify : Data(), mac)
        guard reply.state == .ready else { throw WiFiWireError.unavailable }
        return MacConnection(name: reply.computerName ?? "Paired Mac", model: reply.modelName ?? "Local Whisper",
                             phoneName: reply.phoneName, phoneTag: reply.phoneTag, activityVersion: reply.activityVersion,
                             identificationRequest: reply.identificationRequest)
    }

    func transcribe(_ audio: Data) async throws -> String {
        guard !audio.isEmpty else { throw WiFiWireError.invalidFrame }
        let reply = try await request(audio, mac)
        if reply.state == .noSpeech { throw WiFiWireError.noSpeech }
        guard reply.state == .complete, let text = reply.text else { throw WiFiWireError.unavailable }
        return text
    }
}
