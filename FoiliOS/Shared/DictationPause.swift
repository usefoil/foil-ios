import Foundation

/// One preference per device, shared only by the app and Foil Keyboard.
/// The recorder takes a snapshot before capture so its hint and timing agree.
enum DictationPause: Int, CaseIterable, Codable {
    case manual = 0, short = 2, normal = 5, long = 10

    static let defaultChoice: Self = .manual

    static let key = "foil.dictation.pauseSeconds.v1"
    static var store: UserDefaults? { UserDefaults(suiteName: FoilIOSConstants.appGroupIdentifier) }
    static var current: Self { read(from: store) }

    static func read(from defaults: UserDefaults?) -> Self {
        guard let seconds = defaults?.object(forKey: key) as? Int else { return defaultChoice }
        return Self(rawValue: seconds) ?? defaultChoice
    }

    var title: String {
        switch self {
        case .short: "Short (2s)"
        case .normal: "Normal (5s)"
        case .long: "Long (10s)"
        case .manual: "Manual"
        }
    }

    var hint: String {
        self == .manual ? "Tap again to finish" : "Pause for \(rawValue)s or tap to finish"
    }
}
