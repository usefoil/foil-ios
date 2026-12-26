import Foundation
import CryptoKit

/// The app and extension write separate, immutable items. No shared index or
/// read/modify/write of another process's history, and no audio in defaults.
struct DictationHistory: Sendable {
    struct Entry: Identifiable, Codable, Equatable {
        let id: UUID
        let date: Date
        let text: String
    }

    struct Clip: Identifiable, Equatable {
        let id: UUID
        let date: Date
        let destination: String
        var expires: Date { date.addingTimeInterval(86400) }
        func matches(_ mac: WiFiPairing?) -> Bool {
            mac.map { destination == fingerprint($0) } ?? false
        }
    }

    struct Preferences: Codable, Equatable {
        var days = 30 // zero means until deleted
        var keepFailures = true
    }

    struct Contents: Equatable {
        var entries: [Entry] = []
        var clips: [Clip] = []
    }

    static let shared = DictationHistory(directory: FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: FoilIOSConstants.appGroupIdentifier
    )?.appending(path: "Library/FoilHistory", directoryHint: .isDirectory))

    let directory: URL?
    private static func fingerprint(_ mac: WiFiPairing) -> String {
        SHA256.hash(data: Data(mac.code.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func root() throws -> URL {
        guard var directory else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }

    private func write(_ data: Data, name: String) throws {
        try data.write(to: root().appending(path: name), options: [.atomic, .completeFileProtection])
    }

    func preferences() throws -> Preferences {
        let url = try root().appending(path: "preferences")
        do { return try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: url)) }
        catch CocoaError.fileReadNoSuchFile { return Preferences() }
    }

    func configure(_ value: Preferences) throws {
        try write(JSONEncoder().encode(value), name: "preferences")
    }

    func save(_ text: String, id: UUID, now: Date = Date()) throws {
        let entry = Entry(id: id, date: now, text: text)
        try write(JSONEncoder().encode(entry), name: id.uuidString + ".json")
    }

    private func filename(_ clip: Clip) -> String {
        "\(clip.id.uuidString)_\(Int(clip.date.timeIntervalSince1970))_\(clip.destination).clip"
    }

    @discardableResult
    func retain(_ data: Data, id: UUID, mac: WiFiPairing, now: Date = Date()) throws -> Bool {
        guard !data.isEmpty, try preferences().keepFailures else { return false }
        let clip = Clip(id: id, date: now, destination: Self.fingerprint(mac))
        try write(data, name: filename(clip))
        return true
    }

    func audio(_ clip: Clip, mac: WiFiPairing, now: Date = Date()) throws -> Data {
        guard clip.expires > now, clip.matches(mac) else { throw WiFiWireError.invalidPairing }
        return try Data(contentsOf: root().appending(path: filename(clip)), options: .mappedIfSafe)
    }

    func discard(_ clip: Clip) throws {
        try remove(filename(clip))
    }

    func delete(_ id: UUID) throws {
        try remove(id.uuidString + ".json")
    }

    private func remove(_ name: String) throws {
        let url = try root().appending(path: name)
        do { try FileManager.default.removeItem(at: url) }
        catch CocoaError.fileNoSuchFile { /* Already removed by a concurrent refresh. */ }
    }

    func load(now: Date = Date()) throws -> Contents {
        let days = try preferences().days
        let files = try FileManager.default.contentsOfDirectory(at: root(), includingPropertiesForKeys: nil)
        let names = Set(files.map(\.lastPathComponent))
        var result = Contents()
        for url in files {
            let name = url.deletingPathExtension().lastPathComponent
            switch url.pathExtension {
            case "json":
                guard let id = UUID(uuidString: name) else { continue }
                let entry: Entry
                do { entry = try JSONDecoder().decode(Entry.self, from: Data(contentsOf: url)) }
                catch CocoaError.fileReadNoSuchFile { continue }
                catch is DecodingError {
                    // Isolate a damaged item without hiding the rest of History.
                    continue
                }
                guard entry.id == id else { continue }
                if days > 0 && now.timeIntervalSince(entry.date) >= Double(days) * 86400 {
                    try delete(id)
                } else {
                    result.entries.append(entry)
                }
            case "clip":
                let parts = name.split(separator: "_")
                guard parts.count == 3, let id = UUID(uuidString: String(parts[0])),
                      let seconds = TimeInterval(parts[1]) else { continue }
                let clip = Clip(id: id, date: Date(timeIntervalSince1970: seconds), destination: String(parts[2]))
                // A crash between committing the transcript and removing the
                // recording must never offer the same clip for a second retry.
                if clip.expires <= now || names.contains(id.uuidString + ".json") {
                    try discard(clip)
                } else {
                    result.clips.append(clip)
                }
            default: continue
            }
        }
        result.entries.sort { $0.date > $1.date }
        result.clips.sort { $0.date > $1.date }
        return result
    }
}
