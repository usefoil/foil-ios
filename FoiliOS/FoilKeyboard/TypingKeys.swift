import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

/// Native input works without a session, a network connection or Full Access.
/// No document context is read and key presses go only to the host.
@MainActor
final class TypingKeys: UIStackView {
    private var colors: KeyboardPalette?
    private var shifted = false
    private var symbols = false
    var insert: ((String) -> Void)?
    var backspace: (() -> Void)?
    var nextKeyboard: ((UIView, UIEvent) -> Void)?
    var switchMode: (() -> Void)?
    private let message = UILabel()
    private let mode = UIButton(type: .system)
    private weak var space: UIButton?
    private let rows = UIStackView()

    init() {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 5
        message.font = .preferredFont(forTextStyle: .footnote)
        message.adjustsFontSizeToFitWidth = true
        message.minimumScaleFactor = 0.7
        message.numberOfLines = 2
        message.textAlignment = .center
        message.accessibilityIdentifier = "foil-typing-hint"
        addArrangedSubview(message)
        message.heightAnchor.constraint(equalToConstant: 34).isActive = true
        rows.axis = .vertical
        rows.spacing = 6
        rows.distribution = .fillEqually
        addArrangedSubview(rows)
        mode.setTitle("Mic", for: .normal)
        mode.accessibilityLabel = "Show dictation"
        mode.addAction(UIAction { [weak self] _ in self?.switchMode?() }, for: .touchUpInside)
        reload()
    }

    required init(coder: NSCoder) { fatalError("Programmatic view") }

    func update(access: Bool, canDictate: Bool) {
        let hint = canDictate ? "Tap Mic for dictation." : access
            ? "To dictate, start a session in Foil."
            : "For dictation, enable Allow Full Access in Settings."
        if message.text != hint { message.text = hint }
        mode.isHidden = !canDictate
    }

    func resetLetters() {
        guard shifted || symbols else { return }
        shifted = false
        symbols = false
        reload()
    }

    private func reload() {
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let letters = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        let numbers = ["1234567890", "-/:;()$&@\"", ".,?!'#+="]
        for (index, text) in (symbols ? numbers : letters).enumerated() {
            let row = makeRow()
            if index == 2 && !symbols {
                let shift = key(shifted ? "⇧" : "↑") { [weak self] in
                    self?.shifted.toggle()
                    self?.reload()
                }
                shift.accessibilityLabel = "Shift"
                shift.accessibilityValue = shifted ? "On" : "Off"
                row.addArrangedSubview(shift)
            }
            for letter in text {
                let value = shifted && !symbols ? letter.uppercased() : String(letter)
                let button = key(value) { [weak self] in
                    self?.insert?(value)
                    if self?.shifted == true { self?.shifted = false; self?.reload() }
                }
                button.accessibilityIdentifier = "foil-type-\(value)"
                row.addArrangedSubview(button)
            }
            if index == 2 {
                let delete = key("⌫") { [weak self] in self?.backspace?() }
                delete.accessibilityLabel = "Delete"
                row.addArrangedSubview(delete)
            }
        }
        let bottom = makeRow()
        let globe = UIButton(type: .system)
        globe.setImage(UIImage(systemName: "globe"), for: .normal)
        globe.accessibilityLabel = "Next keyboard"
        globe.accessibilityIdentifier = "foil-typing-next-keyboard"
        globe.addTarget(self, action: #selector(changeKeyboard(_:event:)), for: .allTouchEvents)
        bottom.addArrangedSubview(globe)
        bottom.addArrangedSubview(key(symbols ? "ABC" : "123") { [weak self] in
            self?.symbols.toggle()
            self?.shifted = false
            self?.reload()
        })
        let space = key("Space") { [weak self] in self?.insert?(" ") }
        self.space = space
        bottom.addArrangedSubview(space)
        bottom.addArrangedSubview(key("Return") { [weak self] in self?.insert?("\n") })
        bottom.addArrangedSubview(mode)
        if let colors { apply(colors) }
    }

    func apply(_ palette: KeyboardPalette) {
        colors = palette
        message.textColor = palette.text
        for case let row as UIStackView in rows.arrangedSubviews {
            for case let button as UIButton in row.arrangedSubviews {
                button.layer.cornerRadius = 6
                if button === space || button === mode {
                    palette.styleAction(button)
                } else {
                    palette.styleKey(button)
                }
            }
        }
    }

    @objc private func changeKeyboard(_ sender: UIView, event: UIEvent) { nextKeyboard?(sender, event) }

    private func makeRow() -> UIStackView {
        let row = UIStackView()
        row.distribution = .fillEqually
        row.spacing = 4
        rows.addArrangedSubview(row)
        return row
    }

    private func key(_ text: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(text, for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .body)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}
