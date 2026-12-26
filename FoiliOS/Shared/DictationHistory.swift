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

    // Never evict a still-recoverable recording to make space for a new one.
    static let maxClips = 32

    struct Contents: Equatable {
        var entries: [Entry] = []
        var clips: [Clip] = []
        var damaged: [UUID] = []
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
        guard !data.isEmpty, data.count <= WiFiPipe.maxAudio, try preferences().keepFailures else { return false }
        let files = try FileManager.default.contentsOfDirectory(at: root(), includingPropertiesForKeys: nil)
        guard try recordings(in: files, now: now).count < Self.maxClips else { throw CocoaError(.fileWriteOutOfSpace) }
        let clip = Clip(id: id, date: now, destination: Self.fingerprint(mac))
        try write(data, name: filename(clip))
        return true
    }

    // A crash can leave both files. A damaged transcript is not a completed retry.
    private func committed(_ id: UUID) throws -> Bool {
        let url = try root().appending(path: id.uuidString + ".json")
        do {
            let entry = try JSONDecoder().decode(Entry.self, from: Data(contentsOf: url))
            return entry.id == id && FoilTranscriptQuality.isAcceptable(entry.text)
        } catch CocoaError.fileReadNoSuchFile { return false }
        catch is DecodingError { return false }
    }

    func audio(_ clip: Clip, mac: WiFiPairing, now: Date = Date()) throws -> Data {
        guard clip.expires > now, clip.matches(mac) else { throw WiFiWireError.invalidPairing }
        guard try !committed(clip.id) else { throw CocoaError(.fileReadNoSuchFile) }
        return try Data(contentsOf: root().appending(path: filename(clip)), options: .mappedIfSafe)
    }

    func discard(_ clip: Clip) throws {
        try remove(filename(clip))
    }

    func delete(_ id: UUID) throws {
        try remove(id.uuidString + ".json")
    }

    func clear(_ contents: Contents) throws {
        for entry in contents.entries { try delete(entry.id) }
        // A manual retry may have repaired a damaged entry since this snapshot.
        for id in contents.damaged where try !committed(id) { try delete(id) }
    }

    private func remove(_ name: String) throws {
        let url = try root().appending(path: name)
        do { try FileManager.default.removeItem(at: url) }
        catch CocoaError.fileNoSuchFile { /* Already removed by a concurrent refresh. */ }
    }

    func load(now: Date = Date()) throws -> Contents {
        let days = try preferences().days
        let files = try FileManager.default.contentsOfDirectory(at: root(), includingPropertiesForKeys: nil)
        var result = Contents()
        result.clips = try recordings(in: files, now: now)
        for url in files where url.pathExtension == "json" {
            let name = url.deletingPathExtension().lastPathComponent
            guard let id = UUID(uuidString: name) else { continue }
            let entry: Entry
            do { entry = try JSONDecoder().decode(Entry.self, from: Data(contentsOf: url)) }
            catch CocoaError.fileReadNoSuchFile { continue }
            catch is DecodingError {
                result.damaged.append(id)
                continue
            }
            guard entry.id == id, FoilTranscriptQuality.isAcceptable(entry.text) else { result.damaged.append(id); continue }
            if days > 0 && now.timeIntervalSince(entry.date) >= Double(days) * 86400 {
                try delete(id)
            } else {
                result.entries.append(entry)
            }
        }
        result.entries.sort { $0.date > $1.date }
        return result
    }

    private func recordings(in files: [URL], now: Date) throws -> [Clip] {
        let names = Set(files.map(\.lastPathComponent))
        var clips: [Clip] = []
        for url in files where url.pathExtension == "clip" {
            let name = url.deletingPathExtension().lastPathComponent
            let parts = name.split(separator: "_")
            guard parts.count == 3, let id = UUID(uuidString: String(parts[0])),
                  let seconds = Int64(parts[1]), (0...253402300799).contains(seconds) else { continue }
            let clip = Clip(id: id, date: Date(timeIntervalSince1970: TimeInterval(seconds)), destination: String(parts[2]))
            guard filename(clip) == url.lastPathComponent else { continue }
            // A crash between committing the transcript and removing the
            // recording must never offer the same clip for a second retry.
            if try clip.expires <= now || (names.contains(id.uuidString + ".json") && committed(id)) {
                try discard(clip)
            } else {
                clips.append(clip)
            }
        }
        return clips.sorted { $0.date > $1.date }
    }
}
