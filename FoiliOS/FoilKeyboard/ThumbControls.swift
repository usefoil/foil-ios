import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

/// A short recovery buffer for this presentation of the keyboard only.
/// Never populate it from ordinary typing, the pasteboard or the host document.
@MainActor
final class ThumbControls {
    static let handKey = "foil.keyboard.leftHanded"
    static let balancedKey = "foil.keyboard.balanced"
    var preferences = UserDefaults.standard
    var balanced = false
    let options = UIButton(type: .system)
    let recent = UIButton(type: .system)
    let copy = UIButton(type: .system)
    let elapsed = UILabel()
    let keys = UIStackView()
    let shortcuts = UIStackView()
    let panel = UIView()
    var placement: [NSLayoutConstraint] = []
    var left = false
    var notice: (text: String, expires: Date)?
    private(set) var results: [String] = []
    var clipboard: (String) -> Void = { text in
        UIPasteboard.general.setItems([["public.utf8-plain-text": text]], options: [.localOnly: true])
    }

    func remember(_ text: String) {
        guard !text.isEmpty else { return }
        results.insert(text, at: 0)
        results = Array(results.prefix(5))
        notice = nil
    }

    func reset() {
        closePanel()
        results.removeAll()
        notice = nil
    }

    func closePanel() {
        panel.isHidden = true
        panel.subviews.forEach { $0.removeFromSuperview() }
    }

    func update(at now: Date, since start: Date?, editing: Bool, canOpen: Bool) {
        keys.isHidden = !editing
        shortcuts.isHidden = !editing
        options.isHidden = !canOpen
        if !canOpen && !panel.isHidden { closePanel() }
        copy.isEnabled = !results.isEmpty
        elapsed.isHidden = start == nil
        if let start {
            let seconds = max(0, Int(now.timeIntervalSince(start)))
            elapsed.text = String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
        if let notice, notice.expires <= now { self.notice = nil }
    }
}

extension KeyboardViewController {
    @objc func insertLatest() {
        guard hasFullAccess, bridge.load().insertableTranscript() != nil else { return }
        target = nil
        if let transcript = bridge.consumeTranscriptForInsertion() { deliverTranscript(transcript) }
        refresh()
    }

    @objc func backspace() {
        target = nil
        textDocumentProxy.deleteBackward()
    }

    func deliverTranscript(_ text: String) {
        thumb.remember(text)
        deliver(text)
    }

    func configureShortcuts() {
        globe.accessibilityIdentifier = "foil-keyboard-next"
        globe.accessibilityLabel = "Next keyboard"
        globe.setImage(UIImage(systemName: "globe"), for: .normal)
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
        delete.accessibilityLabel = "Delete"
        delete.addTarget(self, action: #selector(backspace), for: .touchUpInside)

        thumb.options.setPreferredSymbolConfiguration(.init(pointSize: 17), forImageIn: .normal)
        thumb.options.accessibilityIdentifier = "foil-keyboard-options"
        thumb.options.accessibilityLabel = "Keyboard options"
        thumb.options.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        thumb.options.addAction(UIAction { [weak self] _ in self?.showPanel(recents: false) }, for: .touchUpInside)
        thumb.shortcuts.layer.cornerRadius = 17
        thumb.shortcuts.semanticContentAttribute = .forceLeftToRight
        thumb.recent.accessibilityIdentifier = "foil-keyboard-recents"
        thumb.copy.accessibilityIdentifier = "foil-keyboard-copy"
        thumb.shortcuts.addArrangedSubview(thumb.recent)
        thumb.shortcuts.addArrangedSubview(thumb.copy)
        thumb.recent.addAction(UIAction { [weak self] _ in self?.showPanel(recents: true) }, for: .touchUpInside)
        thumb.copy.addAction(UIAction { [weak self] _ in self?.copyResult(0) }, for: .touchUpInside)
        thumb.elapsed.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        thumb.elapsed.accessibilityIdentifier = "foil-keyboard-elapsed"
        thumb.panel.backgroundColor = FoilTheme.side
        thumb.panel.tintColor = FoilTheme.inkColor
        thumb.panel.isHidden = true
        thumb.panel.accessibilityViewIsModal = true
    }

    func restoreLayout() {
        applyLayout(balanced: thumb.preferences.object(forKey: ThumbControls.balancedKey) as? Bool ?? true,
                    left: thumb.preferences.bool(forKey: ThumbControls.handKey))
    }

    private func layoutSelector() -> UISegmentedControl {
        let picker = UISegmentedControl(items: ["Thumb-first", "Balanced"])
        picker.accessibilityIdentifier = "foil-keyboard-layout"
        picker.selectedSegmentIndex = thumb.balanced ? 1 : 0
        picker.heightAnchor.constraint(equalToConstant: 44).isActive = true
        picker.addAction(UIAction { [weak self, weak picker] _ in
            guard let self, let picker, self.hasFullAccess, !self.thumb.panel.isHidden else { return }
            self.thumb.preferences.set(picker.selectedSegmentIndex == 1, forKey: ThumbControls.balancedKey)
            self.restoreLayout()
            self.thumb.closePanel()
            self.refresh()
            UIAccessibility.post(notification: .screenChanged, argument: self.thumb.options)
        }, for: .valueChanged)
        return picker
    }

    private func copyResult(_ index: Int) {
        guard hasFullAccess, thumb.results.indices.contains(index) else { return }
        thumb.clipboard(thumb.results[index])
        thumb.closePanel()
        thumb.notice = ("Copied", Date().addingTimeInterval(1.6))
        UIAccessibility.post(notification: .announcement, argument: "Copied")
        refresh()
    }

    private func showPanel(recents: Bool) {
        guard hasFullAccess, !thumb.options.isHidden, directID == nil else { return }
        thumb.closePanel()
        let panel = thumb.panel
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 4
        let heading = UILabel()
        heading.text = recents ? "Recents" : "Keyboard options"
        heading.textAlignment = .center
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        let back = UIButton(type: .system)
        back.setImage(UIImage(systemName: "chevron.backward"), for: .normal)
        back.accessibilityLabel = "Back to microphone"
        back.addAction(UIAction { [weak self] _ in self?.thumb.closePanel(); self?.refresh() }, for: .touchUpInside)
        let spacer = UIView()
        let header = UIStackView(arrangedSubviews: [back, heading, spacer])
        let scroll = UIScrollView()
        for item in [header, scroll, stack] { item.translatesAutoresizingMaskIntoConstraints = false }
        panel.addSubview(header)
        panel.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: panel.topAnchor),
            header.heightAnchor.constraint(equalToConstant: 44),
            header.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            back.widthAnchor.constraint(equalToConstant: 48),
            spacer.widthAnchor.constraint(equalTo: back.widthAnchor),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -6),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor)
        ])
        if recents {
            addRecents(to: stack)
        } else {
            stack.addArrangedSubview(layoutSelector())
            let flip = UIButton(type: .system)
            flip.setTitle(thumb.left ? "Use right hand" : "Use left hand", for: .normal)
            flip.accessibilityIdentifier = "foil-keyboard-flip"
            flip.addAction(UIAction { [weak self] _ in
                guard let self, self.hasFullAccess else { return }
                self.thumb.preferences.set(!self.thumb.left, forKey: ThumbControls.handKey)
                self.restoreLayout()
                self.thumb.closePanel()
                self.refresh()
            }, for: .touchUpInside)
            flip.heightAnchor.constraint(equalToConstant: 48).isActive = true
            var items = thumb.balanced ? [] : [flip]
            if !fallback.isHidden { items.append(fallback) }
            for button in items {
                button.backgroundColor = FoilTheme.paper
                button.layer.cornerRadius = 12
                stack.addArrangedSubview(button)
            }
        }
        panel.isHidden = false
        refresh()
        UIAccessibility.post(notification: .screenChanged, argument: back)
    }

    private func addRecents(to stack: UIStackView) {
        let note = UILabel()
        note.font = .systemFont(ofSize: 13)
        note.textColor = .secondaryLabel
        note.textAlignment = .center
        note.numberOfLines = 0
        note.text = thumb.results.isEmpty ? "No dictations yet" : "Cleared when you leave Foil Keyboard."
        stack.addArrangedSubview(note)
        for (index, text) in thumb.results.enumerated() {
            let excerpt = UILabel()
            excerpt.text = text
            excerpt.numberOfLines = 2
            excerpt.font = .preferredFont(forTextStyle: .subheadline)
            excerpt.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let add = UIButton(type: .system)
            add.setTitle("Insert", for: .normal)
            add.accessibilityIdentifier = "foil-recent-insert-\(index)"
            add.addAction(UIAction { [weak self] _ in
                guard let self, self.hasFullAccess, self.thumb.results.indices.contains(index) else { return }
                self.target = nil
                self.thumb.closePanel()
                self.deliver(self.thumb.results[index])
                self.refresh()
            }, for: .touchUpInside)
            let copy = UIButton(type: .system)
            copy.setImage(UIImage(systemName: "doc.on.doc"), for: .normal)
            copy.setPreferredSymbolConfiguration(.init(pointSize: 17), forImageIn: .normal)
            copy.accessibilityLabel = "Copy"
            copy.addAction(UIAction { [weak self] _ in self?.copyResult(index) }, for: .touchUpInside)
            let row = UIStackView(arrangedSubviews: [excerpt, add, copy])
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = .init(top: 3, leading: 12, bottom: 3, trailing: 4)
            row.spacing = 8
            row.backgroundColor = FoilTheme.paper
            row.layer.cornerRadius = 12
            stack.addArrangedSubview(row)
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true
            add.widthAnchor.constraint(equalToConstant: 54).isActive = true
            copy.widthAnchor.constraint(equalToConstant: 44).isActive = true
        }
    }
}

extension KeyboardViewController {
    func applyLayout(balanced: Bool, left: Bool) {
        guard thumb.placement.isEmpty || balanced != thumb.balanced || left != thumb.left else { return }
        thumb.balanced = balanced
        thumb.left = left
        NSLayoutConstraint.deactivate(thumb.placement)
        let shortcuts = thumb.shortcuts
        shortcuts.axis = balanced ? .horizontal : .vertical
        shortcuts.distribution = balanced ? .equalSpacing : .fill
        meter.split = balanced
        let diameter: CGFloat = balanced ? 86 : 80
        mic.layer.cornerRadius = diameter / 2
        thumb.placement = [mic.widthAnchor.constraint(equalToConstant: diameter)]
        for (button, title, symbol) in [(thumb.recent, "Recents", "clock.arrow.circlepath"),
                                         (thumb.copy, "Copy last", "doc.on.doc")] {
            var config = UIButton.Configuration.plain()
            config.title = title
            config.image = UIImage(systemName: symbol)
            config.preferredSymbolConfigurationForImage = .init(pointSize: balanced ? 21 : 18)
            config.imagePlacement = balanced ? .top : .leading
            config.imagePadding = balanced ? 15 : 10
            config.titleTextAttributesTransformer = .init { input in
                var output = input
                output.font = .systemFont(ofSize: balanced ? 13 : 15, weight: .medium)
                return output
            }
            if balanced {
                config.contentInsets = .init(top: 10, leading: 0, bottom: 4, trailing: 0)
                config.background.cornerRadius = 0
                config.background.backgroundInsets = .init(top: 0, leading: 17, bottom: 28, trailing: 17)
                thumb.placement.append(button.widthAnchor.constraint(equalToConstant: 80))
            }
            button.configuration = config
            button.contentHorizontalAlignment = balanced ? .center : .leading
            thumb.placement.append(button.heightAnchor.constraint(equalToConstant: balanced ? 74 : 46))
        }
        // Let the host resize continuously without changing the user's hand preference.
        let detailWidth = detail.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -20)
        thumb.placement.append(detailWidth)
        if !balanced && Studio.isPad {
            detailWidth.priority = .init(999)
            thumb.placement += [
                detail.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
                left ? detail.leftAnchor.constraint(equalTo: view.leftAnchor, constant: 10)
                     : detail.rightAnchor.constraint(equalTo: view.rightAnchor, constant: -10)
            ]
        } else {
            thumb.placement.append(detail.centerXAnchor.constraint(equalTo: view.centerXAnchor))
        }
        if balanced {
            let span = shortcuts.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.6, constant: 80)
            if Studio.isPad {
                span.priority = .init(999)
                thumb.placement.append(shortcuts.widthAnchor.constraint(lessThanOrEqualToConstant: 420))
            }
            thumb.placement += [
                mic.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                shortcuts.centerXAnchor.constraint(equalTo: mic.centerXAnchor),
                span,
                meter.widthAnchor.constraint(equalTo: shortcuts.widthAnchor),
                meter.centerYAnchor.constraint(equalTo: mic.centerYAnchor),
                thumb.elapsed.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
                thumb.elapsed.centerYAnchor.constraint(equalTo: status.centerYAnchor)
            ]
        } else {
            thumb.placement += [
                shortcuts.widthAnchor.constraint(equalToConstant: 152),
                meter.widthAnchor.constraint(equalToConstant: 96),
                meter.centerYAnchor.constraint(equalTo: mic.centerYAnchor, constant: -10),
                thumb.elapsed.centerXAnchor.constraint(equalTo: meter.centerXAnchor),
                thumb.elapsed.topAnchor.constraint(equalTo: meter.bottomAnchor, constant: 4),
                left ? mic.leftAnchor.constraint(equalTo: view.leftAnchor, constant: 26)
                     : mic.rightAnchor.constraint(equalTo: view.rightAnchor, constant: -26),
                left ? shortcuts.leftAnchor.constraint(equalTo: mic.rightAnchor, constant: 18)
                     : shortcuts.rightAnchor.constraint(equalTo: mic.leftAnchor, constant: -18)
            ]
        }
        NSLayoutConstraint.activate(thumb.placement)
        styleShortcuts()
        face.styleMic(mic, palette: palette)
    }
}
