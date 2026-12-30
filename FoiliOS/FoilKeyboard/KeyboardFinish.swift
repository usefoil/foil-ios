import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

/// The face and the two overlay panels use the same scalable background. Keep the
/// large surface layer-backed, with just a repeating 2 pt tile for brushed grain.
class KeyboardSurface: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    private let grain = UIView()
    private var folds: [CAShapeLayer] = []
    private var foldedSize = CGSize.zero

    private static let texture: UIColor = {
        let size = CGSize(width: 2, height: 2)
        return UIColor(patternImage: UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.withAlphaComponent(0.08).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 0.5))
            UIColor.black.withAlphaComponent(0.04).setFill()
            context.fill(CGRect(x: 0, y: 0.5, width: 2, height: 0.5))
        })
    }()

    func styleSurface(_ palette: KeyboardPalette) {
        backgroundColor = palette.face
        let gradient = layer as! CAGradientLayer
        let finish: FoilTheme = palette.flat ? .ink : palette.theme
        let stops: [UIColor]
        switch finish {
        case .ink: stops = []
        case .brushed: stops = FoilTheme.brushedStops(dark: palette.dark)
        case .folded: stops = FoilTheme.foldedStops(dark: palette.dark)
        case .chrome: stops = FoilTheme.chromeStops(dark: palette.dark)
        }
        gradient.startPoint = CGPoint(x: 0, y: finish == .brushed ? 0.25 : 0)
        gradient.endPoint = CGPoint(x: 1, y: finish == .brushed ? 0.75 : 1)
        gradient.locations = finish == .brushed ? [0, 0.26, 0.39, 0.71, 1] : nil
        gradient.colors = stops.isEmpty ? nil : stops.map(\.cgColor)
        if finish == .brushed {
            grain.isUserInteractionEnabled = false
            grain.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            grain.frame = bounds
            grain.backgroundColor = Self.texture
            insertSubview(grain, at: 0)
        } else {
            grain.removeFromSuperview()
        }
        if finish == .folded {
            if folds.isEmpty {
                folds = (0..<7).map { _ in
                    let fold = CAShapeLayer()
                    layer.insertSublayer(fold, at: 0)
                    return fold
                }
            }
            for (index, fold) in folds.enumerated() {
                let light = index.isMultiple(of: 2)
                let opacity: CGFloat = light ? (palette.dark ? 0.065 : 0.36) : (palette.dark ? 0.28 : 0.09)
                fold.fillColor = (light ? UIColor.white : UIColor.black).withAlphaComponent(opacity).cgColor
            }
            setNeedsLayout()
        } else if !folds.isEmpty {
            folds.forEach { $0.removeFromSuperlayer() }
            folds.removeAll()
            foldedSize = .zero
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !folds.isEmpty, bounds.size != foldedSize else { return }
        foldedSize = bounds.size
        let w = bounds.width, h = bounds.height
        let pivot = CGPoint(x: w * 0.7, y: h * 0.49)
        let edges = [
            CGPoint(x: 0, y: h * 0.86), .zero, CGPoint(x: w * 0.46, y: 0),
            CGPoint(x: w, y: 0), CGPoint(x: w, y: h * 0.57), CGPoint(x: w, y: h),
            CGPoint(x: w * 0.42, y: h), CGPoint(x: 0, y: h)
        ]
        for (index, fold) in folds.enumerated() {
            let path = UIBezierPath()
            path.move(to: pivot)
            path.addLine(to: edges[index])
            path.addLine(to: edges[index + 1])
            path.close()
            fold.path = path.cgPath
        }
    }
}

extension KeyboardPalette {
    /// Use a UIButton background image, keeping UIKit's symbol above the finish.
    func micBackground(diameter: CGFloat, recording: Bool, enabled: Bool) -> UIImage? {
        guard !flat, theme != .ink else { return nil }
        let size = CGSize(width: diameter, height: diameter)
        let bounds = CGRect(origin: .zero, size: size)
        let inner = bounds.insetBy(dx: 4, dy: 4)
        return UIGraphicsImageRenderer(size: size).image { context in
            if theme == .folded {
                Self.dial.draw(in: bounds)
            } else {
                FoilTheme.color(theme == .chrome ? 0x8C8C90 : 0x66676E).setFill()
                UIBezierPath(ovalIn: bounds).fill()
                FoilTheme.color(theme == .chrome ? 0x09090A : 0xE3E4E6).setFill()
                UIBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
            }
            UIBezierPath(ovalIn: inner).addClip()
            let fill = recording ? stop : (enabled ? micFill : disabled)
            fill.setFill()
            context.fill(inner)
            guard enabled && !recording else { return }
            if theme == .chrome {
                Self.dial.draw(in: inner)
            } else if theme == .brushed {
                Self.linear([FoilTheme.color(0x292930), fill], in: context.cgContext,
                            from: CGPoint(x: 0, y: inner.minY), to: CGPoint(x: 0, y: inner.maxY))
            }
        }
    }

    // One small, stationary dial shared by both mic diameters and the two finishes.
    private static let dial: UIImage = {
        let size = CGSize(width: 86, height: 86)
        let bounds = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIBezierPath(ovalIn: bounds).addClip()
            let dial = CAGradientLayer()
            dial.frame = bounds
            dial.type = .conic
            dial.startPoint = CGPoint(x: 0.5, y: 0.5)
            dial.endPoint = CGPoint(x: 0.64, y: 0.02)
            dial.colors = [0x8D8E93, 0xF3F4F5, 0xB5B6BE, 0xFFFFFF, 0x85878F, 0xD3D5DA, 0xFFFFFF,
                           0xB0B1B6, 0xEEEEEE, 0xFFFFFF, 0x888A93, 0xDDDDDD, 0xFFFFFF, 0x8D8E93]
                .map { FoilTheme.color($0).cgColor }
            dial.locations = [0, 0.09, 0.18, 0.22, 0.30, 0.36, 0.45, 0.53, 0.61, 0.68, 0.77, 0.87, 0.93, 1]
            dial.render(in: context.cgContext)
            context.cgContext.setLineWidth(0.45)
            for inset in stride(from: CGFloat(1), to: 43, by: 2) {
                UIColor.white.withAlphaComponent(0.16).setStroke()
                context.cgContext.strokeEllipse(in: bounds.insetBy(dx: inset, dy: inset))
                UIColor.black.withAlphaComponent(0.075).setStroke()
                context.cgContext.strokeEllipse(in: bounds.insetBy(dx: inset + 0.6, dy: inset + 0.6))
            }
        }
    }()

    private static func linear(_ stops: [UIColor], in context: CGContext, from start: CGPoint, to end: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                       colors: stops.map(\.cgColor) as CFArray, locations: nil) else { return }
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// A narrow image stretches under the label without imposing a key width.
    private static func polish(dark: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 48, height: 16)).image { context in
            linear(FoilTheme.chromeButtonStops(dark: dark), in: context.cgContext,
                   from: .zero, to: CGPoint(x: 46, y: 12))
        }
    }

    private static let lightPolish = polish(dark: false)
    private static let darkPolish = polish(dark: true)

    func styleAction(_ button: UIButton) {
        let silver = theme == .chrome || theme == .folded
        let background = silver && !flat ? (dark ? Self.darkPolish : Self.lightPolish) : nil
        button.clipsToBounds = true
        button.setBackgroundImage(background, for: .normal)
        button.backgroundColor = silver ? FoilTheme.color(0xEFEFF1) : key
        let title = silver ? FoilTheme.color(0x080809) : keyText
        button.setTitleColor(title, for: .normal)
        button.tintColor = title
        outline(button)
    }
}
