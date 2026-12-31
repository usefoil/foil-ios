import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif
#if DEBUG || FOIL_LOCAL_HANDOFF
import SwiftUI

private struct SessionLink: View {
    var colors: KeyboardPalette
    let prepare: () -> URL?

    var body: some View {
        Link(destination: URL(string: "foilios://keyboard-session")!) {
            Image(systemName: "mic.fill")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(Color(uiColor: colors.micIcon))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if let face = colors.micBackground(diameter: 86) {
                        Image(uiImage: face).resizable()
                    } else {
                        Circle().fill(Color(uiColor: colors.micFill))
                        if colors.flat && colors.theme == .folded {
                            Circle().strokeBorder(Color(uiColor: colors.foldedRim), lineWidth: 2)
                        }
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start session in Foil")
        .accessibilityHint("Opens Foil and activates the microphone for five minutes.")
        .accessibilityIdentifier("foil-keyboard-session-link")
        .environment(\.openURL, OpenURLAction { _ in
            guard let url = prepare() else { return .discarded }
            return .systemAction(url)
        })
    }
}
#endif

extension KeyboardViewController {
    func configureControls() {
        view.accessibilityIdentifier = "foil-keyboard-root"
        status.accessibilityIdentifier = "foil-keyboard-status"
        detail.accessibilityIdentifier = "foil-keyboard-message"
        status.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15, weight: .semibold))
        detail.font = .preferredFont(forTextStyle: .footnote)
        for label in [status, detail] {
            label.textAlignment = .center
            label.adjustsFontForContentSizeCategory = true
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.7
            label.numberOfLines = 2
        }
        mic.accessibilityIdentifier = "foil-keyboard-start"
        mic.addTarget(self, action: #selector(tapMic), for: .touchUpInside)
        mic.layer.cornerCurve = .circular
        insert.accessibilityIdentifier = "foil-keyboard-insert-latest"
        insert.setTitle("Insert latest", for: .normal)
        insert.addTarget(self, action: #selector(insertLatest), for: .touchUpInside)
        clear.accessibilityIdentifier = "foil-keyboard-clear-latest"
        var discard = UIButton.Configuration.plain()
        discard.image = UIImage(systemName: "trash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14))
        discard.imagePadding = 4
        discard.contentInsets = .zero
        clear.configuration = discard
        clear.setTitle("Clear", for: .normal)
        clear.addTarget(self, action: #selector(clearLatest), for: .touchUpInside)
        fallback.setTitle("Use app", for: .normal)
        fallback.accessibilityIdentifier = "foil-use-session"
        fallback.addTarget(self, action: #selector(selectSession), for: .touchUpInside)
        fallback.isHidden = true
    }

    func prepareInputMode(returnKey: UIReturnKeyType?, context: HistorySearchContext = .shared) {
        prefersTyping = hasFullAccess && returnKey == .search && context.isActive()
        if prefersTyping { typingKeys.resetLetters() }
    }

    func configureTyping() {
        typingKeys.translatesAutoresizingMaskIntoConstraints = false
        typingKeys.isHidden = true
        view.addSubview(typingKeys)
        typingKeys.insert = { [weak self] text in
            self?.target = nil
            self?.deliver(text)
        }
        typingKeys.backspace = { [weak self] in self?.backspace() }
        typingKeys.nextKeyboard = { [weak self] button, event in self?.handleInputModeList(from: button, with: event) }
        typingKeys.switchMode = { [weak self] in self?.prefersTyping = false; self?.refresh() }
        typeButton.setTitle("ABC", for: .normal)
        typeButton.accessibilityLabel = "Show typing keyboard"
        typeButton.addAction(UIAction { [weak self] _ in
            self?.cancelHandoff()
            self?.prefersTyping = true
            self?.refresh()
        }, for: .touchUpInside)
        NSLayoutConstraint.activate(rowWidth(typingKeys, inset: 5) + [
            typingKeys.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
            typingKeys.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            typingKeys.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
    }

    func updateTyping(access: Bool, canToggle: Bool) {
        let typing = !access || (prefersTyping && canToggle)
        dictationView.isUserInteractionEnabled = thumb.panel.isHidden
        dictationView.accessibilityElementsHidden = !thumb.panel.isHidden
        dictationView.isHidden = typing || !thumb.panel.isHidden
        typingKeys.isHidden = !typing
        if typing { typingKeys.update(access: access, canDictate: canToggle) }
    }

    private func rowWidth(_ row: UIView, inset: CGFloat) -> [NSLayoutConstraint] {
        let fill = row.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -2 * inset)
        guard Studio.isPad else { return [fill] }
        fill.priority = .init(999)
        return [fill, row.widthAnchor.constraint(lessThanOrEqualToConstant: 900)]
    }

    func layoutKeyboard() {
        // A host can load at full screen size before adopting the keyboard
        // height. Keep both touch surfaces tied to the final input bounds.
        for surface in [dictationView, thumb.panel] {
            surface.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(surface)
            NSLayoutConstraint.activate([
                surface.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                surface.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                surface.topAnchor.constraint(equalTo: view.topAnchor),
                surface.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }
        let height = view.heightAnchor.constraint(equalToConstant: Self.inputHeight)
        height.priority = .defaultHigh
        height.isActive = true
        configureShortcuts()
        let brand = face.brand
        brand.text = "Foil"
        brand.font = .systemFont(ofSize: 16, weight: .bold)
        let mark = face.mark
        mark.accessibilityIdentifier = "foil-keyboard-mark"
        let logo = UIStackView(arrangedSubviews: [mark, brand])
        logo.spacing = 4
        let actions = UIStackView(arrangedSubviews: [insert, clear])
        actions.spacing = 16
        let keys = thumb.keys
        keys.spacing = 6
        let space = thumb.space
        space.setTitle("space", for: .normal)
        let enter = UIButton(type: .system)
        enter.setImage(UIImage(systemName: "return"), for: .normal)
        enter.accessibilityLabel = "Return"
        for (key, text) in [(space, " "), (enter, "\n")] {
            key.addAction(UIAction { [weak self] _ in
                self?.target = nil
                self?.deliver(text)
            }, for: .touchUpInside)
        }
        for button in [globe, typeButton, space, enter, delete] {
            button.layer.cornerRadius = 10
            keys.addArrangedSubview(button)
            if button !== space {
                let width = button.widthAnchor.constraint(equalToConstant: 49)
                width.priority = .defaultHigh
                width.isActive = true
                button.setPreferredSymbolConfiguration(.init(pointSize: 18), forImageIn: .normal)
            }
        }
        for button in [insert, clear, fallback] {
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
            button.layer.cornerCurve = .circular
            button.layer.cornerRadius = 22
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 104).isActive = true
        }
        let shortcuts = thumb.shortcuts
        for item in [logo, status, detail, shortcuts, mic, actions, keys, thumb.options, meter, thumb.elapsed] {
            item.translatesAutoresizingMaskIntoConstraints = false
            dictationView.addSubview(item)
        }
        NSLayoutConstraint.activate(rowWidth(keys, inset: 9) + [
            logo.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            logo.centerYAnchor.constraint(equalTo: status.centerYAnchor),
            status.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            status.topAnchor.constraint(equalTo: view.topAnchor, constant: 2),
            status.heightAnchor.constraint(equalToConstant: 44),
            status.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -146),
            thumb.options.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            thumb.options.centerYAnchor.constraint(equalTo: status.centerYAnchor),
            thumb.options.widthAnchor.constraint(equalToConstant: 44),
            thumb.options.heightAnchor.constraint(equalToConstant: 44),
            mic.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -18),
            mic.heightAnchor.constraint(equalTo: mic.widthAnchor),
            shortcuts.centerYAnchor.constraint(equalTo: mic.centerYAnchor),
            meter.centerXAnchor.constraint(equalTo: shortcuts.centerXAnchor),
            meter.heightAnchor.constraint(equalToConstant: 48),
            detail.topAnchor.constraint(equalTo: mic.centerYAnchor, constant: KeyboardFace.height / 2 + 1),
            detail.bottomAnchor.constraint(equalTo: keys.topAnchor, constant: -1),
            keys.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            keys.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            keys.heightAnchor.constraint(equalToConstant: 44),
            actions.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            actions.centerYAnchor.constraint(equalTo: keys.centerYAnchor)
        ])
        restoreLayout()
        #if DEBUG || FOIL_LOCAL_HANDOFF
        // The App Store build keeps the app switch in the user's hands (4.4.1).
        let host = UIHostingController(rootView: SessionLink(colors: palette) { [weak self] in
            self?.prepareSession(manual: false)?.url
        })
        addChild(host)
        let link = host.view!
        link.backgroundColor = .clear
        link.translatesAutoresizingMaskIntoConstraints = false
        link.isHidden = true
        dictationView.addSubview(link)
        NSLayoutConstraint.activate([
            link.centerXAnchor.constraint(equalTo: mic.centerXAnchor),
            link.centerYAnchor.constraint(equalTo: mic.centerYAnchor),
            link.widthAnchor.constraint(equalTo: mic.widthAnchor),
            link.heightAnchor.constraint(equalTo: mic.heightAnchor)
        ])
        host.didMove(toParent: self)
        sessionLink = link
        #endif
    }

    #if DEBUG || FOIL_LOCAL_HANDOFF
    func updateSessionLink(_ colors: KeyboardPalette) {
        let host = children.compactMap { $0 as? UIHostingController<SessionLink> }.first
        host?.rootView.colors = colors
    }
    #endif
}

/// Split the bars around the center mic or keep them in the shortcut area.
final class KeyboardLevelMeter: UIView {
    var split = false { didSet { setNeedsLayout() } }
    private let bars = (0..<10).map { _ in UIView() }
    private var recent = [UInt8](repeating: 0, count: 5)

    init() {
        super.init(frame: .zero)
        isHidden = true
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        for bar in bars {
            bar.bounds.size = CGSize(width: 5, height: 5)
            bar.layer.cornerRadius = 2.5
            addSubview(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    override func layoutSubviews() {
        super.layoutSubviews()
        for (index, bar) in bars.enumerated() {
            let x = split ? CGFloat(24 + 8 * min(index, 9 - index)) : CGFloat(12 + 8 * index)
            bar.center = CGPoint(x: split && index >= 5 ? bounds.width - x : x, y: bounds.midY)
        }
    }

    func display(_ level: UInt8?) {
        guard let level else {
            guard !isHidden else { return }
            isHidden = true
            recent = Array(repeating: 0, count: 5)
            for bar in bars { bar.layer.removeAllAnimations(); bar.bounds.size.height = 5 }
            return
        }
        isHidden = false
        recent.insert(min(12, level), at: 0)
        recent.removeLast()
        let reduced = UIAccessibility.isReduceMotionEnabled
        UIView.animate(withDuration: reduced ? 0 : 0.15, delay: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
            for (i, bar) in self.bars.enumerated() {
                let index = i % 5
                let strength = max(self.recent[index], level / 2)
                bar.bounds.size.height = MicLevel.height(reduced ? 5 : strength, index: index)
                bar.alpha = 0.48 + 0.52 * CGFloat(strength) / 12
            }
        }
    }
}
