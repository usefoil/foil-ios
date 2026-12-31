import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

extension UIButton {
    // A system button dims its title even when it has an explicit highlighted
    // color. Use our own pressed colors while keeping the standard label size.
    static func keyboardTextKey() -> UIButton {
        let button = UIButton(type: .custom)
        button.titleLabel?.font = .systemFont(ofSize: 15)
        return button
    }
}

@MainActor
struct KeyboardPalette {
    let theme: FoilTheme
    let traits: UITraitCollection

    var flat: Bool { traits.accessibilityContrast == .high }
    var dark: Bool { traits.userInterfaceStyle == .dark }
    var hasMetal: Bool { theme != .ink && theme != .system }

    var face: UIColor {
        switch theme {
        case .ink: FoilTheme.paper
        case .brushed: FoilTheme.color(0xD7D8DB)
        case .folded: FoilTheme.color(dark ? 0x202125 : 0xE7E7EA)
        case .chrome: FoilTheme.color(0x101013)
        case .system: .systemBackground
        }
    }

    var text: UIColor {
        switch theme {
        case .ink, .folded: FoilTheme.inkColor
        case .brushed: FoilTheme.color(0x0C0D10)
        case .chrome: .white
        case .system: .label
        }
    }

    var detail: UIColor {
        if flat { return text }
        switch theme {
        case .ink: return FoilTheme.secondary
        case .brushed, .folded, .system: return text
        case .chrome: return FoilTheme.color(0xD6D6DB)
        }
    }

    var key: UIColor {
        switch theme {
        case .ink: FoilTheme.paper
        case .brushed: FoilTheme.color(0x19191B)
        case .folded: FoilTheme.color(dark ? 0x16171A : 0xFBFBFD)
        case .chrome: FoilTheme.color(0x262629)
        case .system: dark && !flat ? .systemGray3 : .tertiarySystemBackground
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

    // UIKit's disabled tint follows the system appearance, but the metal can
    // stay light in dark mode (Brushed) or dark in light mode (Chrome).
    var mutedShortcut: UIColor {
        if flat { return text }
        switch theme {
        case .ink, .system: return FoilTheme.color(dark ? 0xC5C5CA : 0x49494E)
        case .brushed: return FoilTheme.color(dark ? 0x1C1D20 : 0x343539)
        case .folded: return FoilTheme.color(dark ? 0xD2D3D7 : 0x38393D)
        case .chrome: return FoilTheme.color(0xAAABB1)
        }
    }

    var micFill: UIColor {
        switch theme {
        case .ink: text
        case .brushed: FoilTheme.color(0x070708)
        case .folded: FoilTheme.color(flat ? 0x0B0B0E : 0x08080A)
        case .chrome: FoilTheme.color(0xEFEFF1)
        case .system: FoilTheme.systemAction
        }
    }

    var micIcon: UIColor {
        switch theme {
        case .ink: FoilTheme.paper
        case .brushed, .folded, .system: .white
        case .chrome: FoilTheme.color(0x060607)
        }
    }

    var stop: UIColor { FoilTheme.color(0xBF1D28) }
    var disabled: UIColor { FoilTheme.color(0x626267) }
    var foldedRim: UIColor { FoilTheme.color(dark ? 0xD1D2D7 : 0x55555A) }

    func outline(_ view: UIView, onFace: Bool = false) {
        // Brushed shortcuts sit on silver, while the keys sit on the system material.
        let rim = theme == .brushed && dark && !onFace ? (flat ? UIColor.white : FoilTheme.edge) : edge
        view.layer.borderColor = rim.resolvedColor(with: traits).cgColor
        view.layer.borderWidth = flat ? 1.5 : (theme == .system ? 0 : 1)
    }

    func styleKeyTitle(_ button: UIButton, silver: Bool = false) {
        let title = silver ? FoilTheme.color(0x080809) : keyText
        let darkKey = !silver && (dark || theme == .brushed || theme == .chrome)
        button.tintColor = title
        button.setTitleColor(title, for: .normal)
        button.setTitleColor(FoilTheme.color(darkKey ? 0xBABBC1 : 0x313237), for: .highlighted)
    }

    func styleKey(_ button: UIButton) {
        button.backgroundColor = key
        styleKeyTitle(button)
        outline(button)
    }
}

/// Keep the presentation's UI objects intact when the system appearance changes.
final class KeyboardFace: KeyboardSurface {
    static let height: CGFloat = 100
    let brand = UILabel()
    let mark = UIImageView(image: Studio.mark)
    private var recording = false
    private var enabled = true
    private(set) var theme = FoilTheme.ink

    func apply(_ palette: KeyboardPalette, mic: UIButton) {
        theme = palette.theme
        isUserInteractionEnabled = false
        brand.textColor = .label
        mark.tintColor = .label
        styleSurface(palette)
        isHidden = !palette.hasMetal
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

final class KeyboardPanel: UIView {
    weak var heading: UILabel?
    weak var content: UIStackView?

    func apply(_ palette: KeyboardPalette) {
        guard let content else { return }
        tintColor = .label
        heading?.textColor = .label
        for element in content.arrangedSubviews {
            if let row = element as? UIStackView {
                row.backgroundColor = palette.key
                row.tintColor = palette.keyText
                palette.outline(row)
                for case let label as UILabel in row.arrangedSubviews { label.textColor = palette.keyText }
                for case let button as UIButton in row.arrangedSubviews { palette.styleKeyTitle(button) }
            } else if let note = element as? UILabel {
                note.textColor = .label
            } else if let picker = element as? UISegmentedControl {
                let native = palette.theme == .system
                picker.backgroundColor = native ? nil : palette.key
                picker.selectedSegmentTintColor = native ? nil : palette.keyText
                picker.setTitleTextAttributes(native ? nil : [.foregroundColor: palette.keyText], for: .normal)
                picker.setTitleTextAttributes(native ? nil : [.foregroundColor: palette.key], for: .selected)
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
        // The system keyboard material also extends above and below our input
        // view. Let it show through, and keep metal behind the mic and shortcuts.
        view.isOpaque = false
        view.backgroundColor = .clear
        face.translatesAutoresizingMaskIntoConstraints = false
        face.layer.cornerCurve = .continuous
        face.layer.cornerRadius = 24
        face.clipsToBounds = true
        dictationView.insertSubview(face, at: 0)
        NSLayoutConstraint.activate([
            face.leadingAnchor.constraint(equalTo: dictationView.leadingAnchor, constant: 9),
            face.trailingAnchor.constraint(equalTo: dictationView.trailingAnchor, constant: -9),
            face.centerYAnchor.constraint(equalTo: mic.centerYAnchor),
            face.heightAnchor.constraint(equalToConstant: KeyboardFace.height)
        ])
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
        view.tintColor = .label
        status.textColor = .label
        detail.textColor = .label
        meter.subviews.forEach { $0.backgroundColor = colors.text }
        for case let button as UIButton in thumb.keys.arrangedSubviews {
            if button === thumb.space { colors.styleAction(button) } else { colors.styleKey(button) }
        }
        colors.styleAction(insert)
        clear.backgroundColor = theme == .brushed ? .white : colors.key
        colors.outline(clear)
        let darkBackground = theme == .chrome || (theme != .brushed && colors.dark)
        let destructive = FoilTheme.color(theme == .system ? 0xFFB0B4 : 0xFF9094)
        clear.setTitleColor(darkBackground ? destructive : colors.stop, for: .normal)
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
        let balanced = thumb.balanced
        thumb.elapsed.textColor = balanced ? .label : colors.detail
        shortcuts.backgroundColor = balanced ? .clear : colors.shortcut
        colors.outline(shortcuts, onFace: true)
        if balanced { shortcuts.layer.borderWidth = 0 }
        for button in [thumb.recent, thumb.copy] {
            guard var config = button.configuration else { continue }
            config.baseForegroundColor = colors.text
            if balanced {
                let disc = config.background.customView ?? UIView()
                disc.isUserInteractionEnabled = false
                disc.backgroundColor = colors.shortcut
                disc.layer.cornerCurve = .circular
                disc.layer.cornerRadius = 23
                colors.outline(disc, onFace: true)
                config.background.customView = disc
            }
            button.configuration = config
            button.configurationUpdateHandler = { button in
                guard var config = button.configuration else { return }
                let disabled = !button.isEnabled
                let foreground = disabled || button.isHighlighted ? colors.mutedShortcut : colors.text
                config.preferredSymbolConfigurationForImage = .init(
                    pointSize: balanced ? 21 : 18, weight: disabled && !colors.flat ? .light : .regular
                )
                config.titleTextAttributesTransformer = .init { input in
                    var output = input
                    output.font = .systemFont(ofSize: balanced ? 13 : 15, weight: disabled ? .regular : .medium)
                    output.foregroundColor = foreground
                    return output
                }
                config.imageColorTransformer = .init { _ in foreground }
                button.configuration = config
            }
        }
    }
}
