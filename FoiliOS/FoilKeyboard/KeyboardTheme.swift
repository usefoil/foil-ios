import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

@MainActor
struct KeyboardPalette {
    let theme: FoilTheme
    let traits: UITraitCollection

    var metal: Bool { theme == .brushed }
    var flat: Bool { traits.accessibilityContrast == .high }
    var dark: Bool { traits.userInterfaceStyle == .dark }

    var face: UIColor { metal ? FoilTheme.color(0xD7D8DB) : FoilTheme.paper }
    var text: UIColor { metal ? FoilTheme.color(0x0C0D10) : FoilTheme.inkColor }
    var detail: UIColor { metal || flat ? text : FoilTheme.secondary }
    var key: UIColor { metal ? FoilTheme.color(0x19191B) : FoilTheme.paper }
    var keyText: UIColor { metal ? .white : text }
    var edge: UIColor { flat || metal ? text : FoilTheme.edge }
    var shortcut: UIColor { metal ? UIColor.white.withAlphaComponent(flat ? 1 : 0.45) : FoilTheme.paper }
    var micFill: UIColor { metal ? FoilTheme.color(0x070708) : text }
    var micIcon: UIColor { metal ? .white : FoilTheme.paper }
    var stop: UIColor { FoilTheme.color(0xBF1D28) }

    func outline(_ view: UIView) {
        view.layer.borderColor = edge.resolvedColor(with: traits).cgColor
        view.layer.borderWidth = flat ? 1.5 : 1
    }

    func styleKey(_ button: UIButton) {
        button.backgroundColor = key
        button.tintColor = keyText
        button.setTitleColor(keyText, for: .normal)
        outline(button)
    }
}

/// Keep the finish behind the live controls. Only the gradient stretches on resize.
final class KeyboardFace: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    let brand = UILabel()
    let mark = UIImageView(image: Studio.mark)
    private let grain = UIView()
    private var recording = false
    private var enabled = true
    private(set) var theme = FoilTheme.ink

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        grain.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(grain)
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    private static let texture: UIColor = {
        let size = CGSize(width: 2, height: 2)
        return UIColor(patternImage: UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.withAlphaComponent(0.08).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 0.5))
            UIColor.black.withAlphaComponent(0.04).setFill()
            context.fill(CGRect(x: 0, y: 0.5, width: 2, height: 0.5))
        })
    }()

    func apply(_ palette: KeyboardPalette, mic: UIButton) {
        theme = palette.theme
        brand.textColor = palette.text
        mark.tintColor = palette.text
        backgroundColor = palette.face
        let gradient = layer as! CAGradientLayer
        let brushed = palette.metal && !palette.flat
        gradient.startPoint = CGPoint(x: 0, y: 0.25)
        gradient.endPoint = CGPoint(x: 1, y: 0.75)
        gradient.locations = [0, 0.26, 0.39, 0.71, 1]
        gradient.colors = brushed ? FoilTheme.brushedStops(dark: palette.dark).map(\.cgColor) : nil
        grain.backgroundColor = brushed ? Self.texture : nil
        styleMic(mic, palette: palette)
    }

    func updateMic(_ mic: UIButton, palette: KeyboardPalette, recording: Bool, enabled: Bool) {
        guard self.recording != recording || self.enabled != enabled else { return }
        self.recording = recording
        self.enabled = enabled
        styleMic(mic, palette: palette)
    }

    func styleMic(_ mic: UIButton, palette: KeyboardPalette) {
        let rim = palette.metal && !palette.flat
        let fill = recording ? palette.stop : (enabled ? palette.micFill : FoilTheme.color(0x626267))
        mic.tintColor = recording || !enabled ? .white : palette.micIcon
        mic.backgroundColor = rim ? .clear : fill
        // A button owns the order of its image subviews. Use its background slot so the
        // metallic face cannot obscure the live mic or stop symbol when UIKit relayouts.
        let top = enabled && !recording ? FoilTheme.color(0x292930) : fill
        let image = rim ? metalButton(diameter: mic.layer.cornerRadius * 2, top: top, bottom: fill) : nil
        mic.setBackgroundImage(image, for: .normal)
    }

    private func metalButton(diameter: CGFloat, top: UIColor, bottom: UIColor) -> UIImage {
        let size = CGSize(width: diameter, height: diameter)
        let bounds = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size).image { context in
            FoilTheme.color(0x66676E).setFill()
            UIBezierPath(ovalIn: bounds).fill()
            FoilTheme.color(0xE3E4E6).setFill()
            UIBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
            let inner = bounds.insetBy(dx: 4, dy: 4)
            UIBezierPath(ovalIn: inner).addClip()
            bottom.setFill()
            context.fill(inner)
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [top.cgColor, bottom.cgColor] as CFArray, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0, y: inner.minY),
                                                      end: CGPoint(x: 0, y: inner.maxY), options: [])
            }
        }
    }
}

extension KeyboardViewController {
    #if !KEYBOARD_TESTS
    var recorderPage: URL? { Bundle.main.url(forResource: "Record", withExtension: "html") }
    #endif
    var theme: FoilTheme { face.theme }
    var palette: KeyboardPalette { KeyboardPalette(theme: theme, traits: view.traitCollection) }

    func installTheme() {
        face.frame = view.bounds
        face.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insertSubview(face, at: 0)
        view.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
            [weak self] (_: UIView, _: UITraitCollection) in
            guard let self else { return }
            self.applyTheme(self.theme)
        }
        applyTheme(.ink)
    }

    func applyTheme(_ theme: FoilTheme) {
        let colors = KeyboardPalette(theme: theme, traits: view.traitCollection)
        face.apply(colors, mic: mic)
        view.backgroundColor = colors.face
        view.tintColor = colors.text
        status.textColor = colors.text
        detail.textColor = colors.detail
        thumb.elapsed.textColor = colors.detail
        meter.subviews.forEach { $0.backgroundColor = colors.text }
        thumb.keys.arrangedSubviews.compactMap { $0 as? UIButton }.forEach(colors.styleKey)
        for button in [insert, clear] {
            button.backgroundColor = colors.metal ? UIColor.white : colors.face
            colors.outline(button)
        }
        clear.setTitleColor(colors.metal || !colors.dark ? colors.stop : FoilTheme.color(0xFF8589), for: .normal)
        typingKeys.apply(colors)
        styleShortcuts()
        #if DEBUG || FOIL_LOCAL_HANDOFF
        updateSessionLink(colors)
        #endif
        recorder?.apply(theme: theme)
    }

    func styleShortcuts() {
        let colors = palette
        let shortcuts = thumb.shortcuts
        shortcuts.backgroundColor = thumb.balanced ? .clear : colors.shortcut
        colors.outline(shortcuts)
        if thumb.balanced { shortcuts.layer.borderWidth = 0 }
        for button in [thumb.recent, thumb.copy] {
            guard var config = button.configuration else { continue }
            config.baseForegroundColor = colors.text
            if thumb.balanced {
                let disc = config.background.customView ?? UIView()
                disc.isUserInteractionEnabled = false
                disc.backgroundColor = colors.shortcut
                disc.layer.cornerCurve = .circular
                disc.layer.cornerRadius = 23
                colors.outline(disc)
                config.background.customView = disc
            }
            button.configuration = config
        }
    }
}
