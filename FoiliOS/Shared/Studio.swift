import UIKit

/// Shared by the containing app and keyboard. Keep the mark template transparent
/// so the slots reveal the surface underneath in both appearances.
enum Studio {
    @MainActor static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    @MainActor static var deviceName: String { isPad ? "iPad" : "iPhone" }

    static let teal = color(0x0B4144)
    static let gold = color(0xFFC34E)
    static let switchOn = adaptive(0x118375, 0x26826E)
    static let accent = adaptive(0x096860, 0x96E3CF)
    static let onAccent = adaptive(0xFFFFFF, 0x103C37)
    static let paper = adaptive(0xF2F5F2, 0x111918)
    static let surface = adaptive(0xFFFFFF, 0x202C2B)
    static let keyboard = adaptive(0xE5ECEA, 0x172220)
    static let key = adaptive(0xFFFFFF, 0x34413F)
    static let mist = adaptive(0xDFF1EA, 0x274943)

    private static func color(_ value: Int) -> UIColor {
        UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    private static func adaptive(_ light: Int, _ dark: Int) -> UIColor {
        UIColor { color($0.userInterfaceStyle == .dark ? dark : light) }
    }

    @MainActor static let mark: UIImage = {
        let size = CGSize(width: 23, height: 18)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 9  // Also used at 60 points in the empty History state.
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            context.setFillColor(UIColor.black.cgColor)
            context.fillEllipse(in: CGRect(x: 0.3, y: 1, width: 5.4, height: 16))
            context.fill(CGRect(x: 3, y: 1, width: 17, height: 16))
            context.fillEllipse(in: CGRect(x: 17.3, y: 1, width: 5.4, height: 16))
            context.setBlendMode(.clear)
            context.fillEllipse(in: CGRect(x: 1.6, y: 2.4, width: 2.8, height: 13.2))
            let heights: [CGFloat] = [3.5, 7.5, 10.5, 7.5, 13.5, 8.5, 3.5]
            for (index, height) in heights.enumerated() {
                let rect = CGRect(x: 6 + CGFloat(index) * 2.25, y: 9 - height / 2, width: 1.5, height: height)
                UIBezierPath(roundedRect: rect, cornerRadius: 0.75).fill()
            }
        }.withRenderingMode(.alwaysTemplate)
    }()
}
