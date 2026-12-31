import UIKit

/// The finish follows this device. The system owns the separate light/dark choice.
enum FoilTheme: String, CaseIterable, Sendable {
    case ink, brushed, folded, chrome, system

    var title: String {
        switch self {
        case .ink: "Ink"
        case .brushed: "Brushed Aluminum"
        case .folded: "Folded Foil"
        case .chrome: "Black Chrome"
        case .system: "System"
        }
    }

    static let key = "foil.appearance.finish.v1"
    static var store: UserDefaults? { UserDefaults(suiteName: FoilIOSConstants.appGroupIdentifier) }

    static func read(from store: UserDefaults?, phone: Bool) -> Self {
        guard phone, let id = store?.object(forKey: key) as? String else { return .ink }
        return Self(rawValue: id) ?? .ink
    }

    @MainActor static var canChoose: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    @MainActor static func current() -> Self {
        read(from: store, phone: canChoose)
    }

    @MainActor static func save(_ theme: Self) {
        guard canChoose else { return }
        store?.set(theme.rawValue, forKey: key)
    }

    static let inkColor = adaptive(0x0A0A0B, 0xFFFFFF)
    static let paper = adaptive(0xFFFFFF, 0x0A0A0B)
    static let secondary = adaptive(0x535358, 0xBFBFC3)
    static let rule = adaptive(0xD3D3D5, 0x434348)
    static let edge = adaptive(0x99999F, 0x77777D)
    static let side = adaptive(0xF6F6F7, 0x151517)

    // Keep white glyphs and text readable on our custom blue controls.
    static let systemAction = UIColor { traits in
        if traits.accessibilityContrast == .high { return color(0x004FAF) }
        return color(traits.userInterfaceStyle == .dark ? 0x006CDF : 0x0066D8)
    }

    // System leaves toggle appearance to iOS.
    var switchTrack: UIColor? {
        switch self {
        case .system: nil
        case .ink, .chrome: Self.adaptive(0x0A0A0B, 0x77777D)
        case .brushed, .folded: Self.adaptive(0x535358, 0x85868B)
        }
    }

    static func brushedStops(dark: Bool) -> [UIColor] {
        let values = dark
            ? [0x8C8F95, 0xC7C9CC, 0xE9E9EB, 0xA4A6AC, 0xCCCED3]
            : [0xACADB2, 0xE1E2E4, 0xF1F1F3, 0xC4C5C9, 0xE8E9EB]
        return values.map(color)
    }

    static func foldedStops(dark: Bool) -> [UIColor] {
        let values = dark
            ? [0x131417, 0x3F4045, 0x292A2D, 0x101114, 0x38393D, 0x222327, 0x414247, 0x17181B]
            : [0xFBFBFC, 0xBFC0C5, 0xEEEFF2, 0xFFFFFF, 0xC7C8CD, 0xE7E8EC, 0xCCCDD1, 0xFDFDFE]
        return values.map(color)
    }

    static func chromeStops(dark: Bool) -> [UIColor] {
        (dark ? [0x212125, 0x0C0C0F, 0x040405] : [0x2B2B30, 0x101013, 0x060607]).map(color)
    }

    static func chromeButtonStops(dark: Bool) -> [UIColor] {
        let values = dark
            ? [0xB4B5BA, 0xF0F0F3, 0xA0A1A6, 0xE2E3E6, 0xAEB0B4]
            : [0xC7C7CB, 0xFFFFFF, 0xA7A8AC, 0xF4F4F6, 0xBFC0C4]
        return values.map(color)
    }

    static func color(_ value: Int) -> UIColor {
        UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    private static func adaptive(_ light: Int, _ dark: Int) -> UIColor {
        UIColor { color($0.userInterfaceStyle == .dark ? dark : light) }
    }
}
