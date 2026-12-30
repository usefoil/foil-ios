import UIKit

/// Shared by the containing app and keyboard. Keep the mark template transparent
/// so the slots reveal the surface underneath in both appearances.
enum Studio {
    @MainActor static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    @MainActor static var deviceName: String { isPad ? "iPad" : "iPhone" }

    static let accent = FoilTheme.inkColor
    static let paper = FoilTheme.paper
    static let surface = FoilTheme.side
    static let mist = FoilTheme.rule
    static let keyboard = FoilTheme.paper
    static let key = FoilTheme.side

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
