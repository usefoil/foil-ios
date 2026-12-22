import Foundation

/// Each process appends to its own key. Never read or write audio, field
/// contents, transcripts, device names, host apps or pairing secrets here.
struct DictationTrail {
    enum Stage: String, Codable {
        case identified = "Identified on Mac"
        case recording = "Recording started"
        case discarded = "Recording discarded"
        case sending = "Sending to Mac"
        case received = "Transcript received"
        case noSpeech = "No speech"
        case failed = "Mac request failed"
        case cancelled = "Request canceled"
        case insertion = "Insertion requested"
    }

    struct Entry: Codable, Identifiable {
        let id: UUID
        let request: UUID
        let date: Date
        let stage: Stage
    }

    private let defaults: UserDefaults?
    private let app = "foil.activity.app.v1"
    private let keyboard = "foil.activity.keyboard.v1"

    init(defaults: UserDefaults? = UserDefaults(suiteName: FoilIOSConstants.appGroupIdentifier)) {
        self.defaults = defaults
    }

    private func read(_ key: String) -> [Entry] {
        guard let data = defaults?.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    var entries: [Entry] { (read(app) + read(keyboard)).sorted { $0.date > $1.date } }

    func record(_ stage: Stage, _ request: UUID) {
        append(stage, request, to: stage == .insertion ? keyboard : app)
    }

    func recordFromKeyboard(_ stage: Stage, _ request: UUID) {
        append(stage, request, to: keyboard)
    }

    private func append(_ stage: Stage, _ request: UUID, to key: String) {
        let entry = Entry(id: UUID(), request: request, date: Date(), stage: stage)
        let rows = [entry] + read(key).prefix(29)
        if let data = try? JSONEncoder().encode(rows) { defaults?.set(data, forKey: key) }
    }

    func clear() {
        defaults?.removeObject(forKey: app)
        defaults?.removeObject(forKey: keyboard)
    }
}
