import Foundation

enum FoilIOSConstants {
    static let appGroupIdentifier = "group.com.neonwatty.FoilIOS"
    static let fakeTranscript = "Foil keyboard shell"
    static let appURLScheme = "foilios"
}

/// Scope the initial ABC layout to Foil's foreground History search.
/// Only a timestamp crosses processes. Expire it if the app exits abruptly.
struct HistorySearchContext {
    static let shared = HistorySearchContext(defaults: UserDefaults(suiteName: FoilIOSConstants.appGroupIdentifier))
    let defaults: UserDefaults?
    private let key = "foil.history.searchActiveAt"

    func setActive(_ active: Bool, now: Date = Date()) {
        if active { defaults?.set(now, forKey: key) }
        else { defaults?.removeObject(forKey: key) }
    }

    func isActive(now: Date = Date()) -> Bool {
        guard let start = defaults?.object(forKey: key) as? Date else { return false }
        return (0..<90).contains(now.timeIntervalSince(start))
    }
}
