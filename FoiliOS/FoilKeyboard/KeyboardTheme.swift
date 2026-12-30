import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

@MainActor
struct KeyboardPalette {
    let theme: FoilTheme
    let traits: UITraitCollection

    var flat: Bool { traits.accessibilityContrast == .high }
    var dark: Bool { traits.userInterfaceStyle == .dark }

    var face: UIColor {
        switch theme {
        case .ink: FoilTheme.paper
        case .brushed: FoilTheme.color(0xD7D8DB)
        case .folded: FoilTheme.color(dark ? 0x202125 : 0xE7E7EA)
        case .chrome: FoilTheme.color(0x101013)
        }
    }

    var text: UIColor {
        switch theme {
        case .ink, .folded: FoilTheme.inkColor
        case .brushed: FoilTheme.color(0x0C0D10)
        case .chrome: .white
        }
    }

    var detail: UIColor {
        if flat { return text }
        switch theme {
        case .ink: return FoilTheme.secondary
        case .brushed, .folded: return text
        case .chrome: return FoilTheme.color(0xD6D6DB)
        }
    }

    var key: UIColor {
        switch theme {
        case .ink: FoilTheme.paper
        case .brushed: FoilTheme.color(0x19191B)
        case .folded: FoilTheme.color(dark ? 0x16171A : 0xFBFBFD)
        case .chrome: FoilTheme.color(0x262629)
        }
    }

    var keyText: UIColor { theme == .brushed ? .white : text }

    var edge: UIColor {
        if flat || theme == .brushed { return text }
        return theme == .chrome ? FoilTheme.color(0x737379) : FoilTheme.edge
    }

    var shortcut: UIColor {
        theme == .brushed ? UIColor.white.withAlphaComponent(flat ? 1 : 0.45) : key
    }

    var micFill: UIColor {
        switch theme {
        case .ink: text
        case .brushed: FoilTheme.color(0x070708)
        case .folded: FoilTheme.color(flat ? 0x0B0B0E : 0x08080A)
        case .chrome: FoilTheme.color(0xEFEFF1)
        }
    }

    var micIcon: UIColor {
        switch theme {
        case .ink: FoilTheme.paper
        case .brushed, .folded: .white
        case .chrome: FoilTheme.color(0x060607)
        }
    }

    var stop: UIColor { FoilTheme.color(0xBF1D28) }
    var disabled: UIColor { FoilTheme.color(0x626267) }
    var foldedRim: UIColor { FoilTheme.color(dark ? 0xD1D2D7 : 0x55555A) }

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

/// Keep the presentation's UI objects intact when the system appearance changes.
final class KeyboardFace: KeyboardSurface {
    let brand = UILabel()
    let mark = UIImageView(image: Studio.mark)
    private var recording = false
    private var enabled = true
    private(set) var theme = FoilTheme.ink

    func apply(_ palette: KeyboardPalette, mic: UIButton) {
        theme = palette.theme
        isUserInteractionEnabled = false
        brand.textColor = palette.text
        mark.tintColor = palette.text
        styleSurface(palette)
        styleMic(mic, palette: palette)
    }

    func updateMic(_ mic: UIButton, palette: KeyboardPalette, recording: Bool, enabled: Bool) {
        guard self.recording != recording || self.enabled != enabled else { return }
        self.recording = recording
        self.enabled = enabled
        styleMic(mic, palette: palette)
    }

    func styleMic(_ mic: UIButton, palette: KeyboardPalette) {
        let image = palette.micBackground(diameter: mic.layer.cornerRadius * 2, recording: recording, enabled: enabled)
        let fill = recording ? palette.stop : (enabled ? palette.micFill : palette.disabled)
        mic.tintColor = recording || !enabled ? .white : palette.micIcon
        mic.backgroundColor = image == nil ? fill : .clear
        mic.setBackgroundImage(image, for: .normal)
        mic.layer.borderWidth = palette.flat && palette.theme == .folded ? 2 : 0
        mic.layer.borderColor = palette.foldedRim.cgColor
    }
}

final class KeyboardPanel: KeyboardSurface {
    weak var heading: UILabel?
    weak var content: UIStackView?

    func apply(_ palette: KeyboardPalette) {
        guard let content else { return }
        styleSurface(palette)
        tintColor = palette.text
        heading?.textColor = palette.text
        for element in content.arrangedSubviews {
            if let row = element as? UIStackView {
                row.backgroundColor = palette.key
                row.tintColor = palette.keyText
                palette.outline(row)
                for case let label as UILabel in row.arrangedSubviews { label.textColor = palette.keyText }
            } else if let note = element as? UILabel {
                note.textColor = palette.detail
            } else if let picker = element as? UISegmentedControl {
                picker.backgroundColor = palette.key
                picker.selectedSegmentTintColor = palette.keyText
                picker.setTitleTextAttributes([.foregroundColor: palette.keyText], for: .normal)
                picker.setTitleTextAttributes([.foregroundColor: palette.key], for: .selected)
                palette.outline(picker)
            } else if let button = element as? UIButton {
                palette.styleAction(button)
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
        for case let button as UIButton in thumb.keys.arrangedSubviews {
            if button === thumb.space { colors.styleAction(button) } else { colors.styleKey(button) }
        }
        colors.styleAction(insert)
        clear.backgroundColor = theme == .brushed ? .white : colors.key
        colors.outline(clear)
        let darkBackground = theme == .chrome || (theme != .brushed && colors.dark)
        clear.setTitleColor(darkBackground ? FoilTheme.color(0xFF9094) : colors.stop, for: .normal)
        clear.setTitleColor(colors.text, for: .highlighted)
        typingKeys.apply(colors)
        thumb.panel.apply(colors)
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
