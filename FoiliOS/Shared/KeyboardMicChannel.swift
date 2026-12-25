import Foundation

// Only the app publishes status. Only the visible keyboard sends commands.
// No samples, text, credentials or host document IDs cross this channel.
struct KeyboardMicChannel {
    // Five minutes to start a clip. Once started, each clip has its own deadline.
    static let standby: TimeInterval = 300
    static let clipLimit: TimeInterval = 600
    // Allow room for AAC packet tables and MP4 framing below the Mac's 4 MiB cap.
    static let audioBitRate = 40_000

    static func warning(until deadline: Date?, at now: Date) -> String? {
        guard let deadline else { return nil }
        let seconds = deadline.timeIntervalSince(now)
        guard seconds <= 30 else { return nil }
        return seconds > 0 ? "Auto-stop in \(Int(ceil(seconds)))s" : "Finishing…"
    }

    // A user tap authorizes one short-lived request to prepare the mic.
    // It never authorizes starting a clip or inserting into the old field.
    struct SessionRequest: Codable, Equatable {
        let id: UUID
        let sent: Date
        let manual: Bool

        var url: URL { URL(string: "\(FoilIOSConstants.appURLScheme)://keyboard-session/\(id.uuidString)")! }

        func isFresh(at now: Date) -> Bool { (0..<20).contains(now.timeIntervalSince(sent)) }
    }

    func requestSession(manual: Bool, now: Date = Date()) throws -> SessionRequest {
        let request = SessionRequest(id: UUID(), sent: now, manual: manual)
        try write(request, "mic-launch")
        return request
    }

    func isPending(_ request: SessionRequest, at now: Date = Date()) -> Bool {
        request.isFresh(at: now) && read("mic-launch") == request
    }

    func cancelSessionRequest(_ request: SessionRequest) {
        guard let directory, read("mic-launch") == request else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("mic-launch"))
    }

    // Only the containing app consumes requests, on the main actor.
    @MainActor
    func takeSessionRequest(url: URL?, now: Date = Date()) -> SessionRequest? {
        guard let directory, let request: SessionRequest = read("mic-launch"),
              request.manual ? url == nil : url == request.url else { return nil }
        do { try FileManager.default.removeItem(at: directory.appendingPathComponent("mic-launch")) }
        catch { return nil }
        return request.isFresh(at: now) ? request : nil
    }

    struct Status: Codable, Equatable {
        enum Phase: String, Codable { case ready, recording, processing }
        let session: UUID
        let expires: Date
        let usesGroq: Bool
        var usesMac = false
        var pause: DictationPause?
        var stopAfterPause = false
        // Older sessions can explicitly request automatic stopping without a duration.
        var effectivePause: DictationPause { stopAfterPause ? (pause ?? .normal) : .manual }
        var finishHint: String { effectivePause.hint }
        var recordingDeadline: Date?
        var pauseDetected = false
        var level: UInt8? // One transient meter value, present only while capturing a clip.
        var phase: Phase = .ready
        var request: UUID?
        var note: String?
        var heartbeat = Date()

        func isLive(at now: Date) -> Bool {
            (phase != .ready || now < expires) && (0..<3).contains(now.timeIntervalSince(heartbeat))
        }
    }

    struct Command: Codable {
        enum Action: String, Codable { case start, stop, cancel, keepAlive }
        let action: Action
        let session: UUID
        let request: UUID
        var sent = Date()

        func applies(to state: Status, at now: Date) -> Bool {
            guard session == state.session,
                  (0..<2).contains(now.timeIntervalSince(sent)) else { return false }
            switch action {
            case .start: return now < state.expires && state.phase == .ready && state.request != request
            default: return state.phase == .recording && state.request == request
            }
        }
    }

    private let directory: URL?
    init(directory: URL? = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: FoilIOSConstants.appGroupIdentifier
    )?.appendingPathComponent("Library", isDirectory: true)) {
        self.directory = directory
    }

    func current(at now: Date = Date()) -> Status? {
        guard let status: Status = read("mic-status"), status.isLive(at: now) else { return nil }
        return status
    }

    func command() -> Command? { read("mic-command") }
    func send(_ command: Command) throws { try write(command, "mic-command") }
    func publish(_ status: Status) throws { try write(status, "mic-status") }
    func close() {
        guard let directory else { return }
        for name in ["mic-status", "mic-command"] {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    private func read<T: Decodable>(_ name: String) -> T? {
        guard let directory, let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func write(_ value: some Encodable, _ name: String) throws {
        guard let directory else { throw CocoaError(.fileWriteNoPermission) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}

struct KeyboardInsertionTarget {
    let request: UUID
    let document: UUID

    func matches(_ snapshot: FoilKeyboardSnapshot, document current: UUID) -> Bool {
        current == document && request == snapshot.dictationID && snapshot.insertableTranscript() != nil
    }
}
