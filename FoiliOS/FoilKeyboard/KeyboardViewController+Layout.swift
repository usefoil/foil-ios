import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif
#if DEBUG || FOIL_LOCAL_HANDOFF
import SwiftUI

private struct SessionLink: View {
    let prepare: () -> URL?

    var body: some View {
        Link(destination: URL(string: "foilios://keyboard-session")!) {
            Image(systemName: "mic.fill")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 112, height: 112)
                .background(Color(uiColor: .systemIndigo), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 7))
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
    func configureTyping() {
        typingKeys.translatesAutoresizingMaskIntoConstraints = false
        typingKeys.backgroundColor = .systemBackground
        typingKeys.isHidden = true
        view.addSubview(typingKeys)
        typingKeys.insert = { [weak self] text in
            self?.target = nil
            self?.deliver(text)
        }
        typingKeys.backspace = { [weak self] in self?.backspace() }
        typingKeys.nextKeyboard = { [weak self] button, event in self?.handleInputModeList(from: button, with: event) }
        typingKeys.switchMode = { [weak self] in self?.prefersTyping = false; self?.refresh() }
        typeButton.translatesAutoresizingMaskIntoConstraints = false
        typeButton.setTitle("ABC", for: .normal)
        typeButton.accessibilityLabel = "Show typing keyboard"
        typeButton.addAction(UIAction { [weak self] _ in
            self?.cancelHandoff()
            self?.prefersTyping = true
            self?.refresh()
        }, for: .touchUpInside)
        dictationView.addSubview(typeButton)
        NSLayoutConstraint.activate([
            typingKeys.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
            typingKeys.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            typingKeys.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
            typingKeys.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -5),
            typeButton.leadingAnchor.constraint(equalTo: globe.trailingAnchor, constant: 4),
            typeButton.centerYAnchor.constraint(equalTo: globe.centerYAnchor),
            typeButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            typeButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    func updateTyping(access: Bool, canToggle: Bool) {
        let typing = !access || (prefersTyping && canToggle)
        typeButton.isHidden = !canToggle
        dictationView.isHidden = typing
        typingKeys.isHidden = !typing
        if typing { typingKeys.update(access: access, canDictate: canToggle) }
    }

    func layoutKeyboard() {
        dictationView.frame = view.bounds
        dictationView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(dictationView)
        let actions = UIStackView(arrangedSubviews: [insert, clear, fallback])
        actions.spacing = 18
        for item in [status, detail, mic, globe, delete, actions] {
            item.translatesAutoresizingMaskIntoConstraints = false
            dictationView.addSubview(item)
        }
        meter.translatesAutoresizingMaskIntoConstraints = false
        dictationView.addSubview(meter)
        NSLayoutConstraint.activate([
            meter.centerXAnchor.constraint(equalTo: mic.centerXAnchor),
            meter.centerYAnchor.constraint(equalTo: mic.centerYAnchor),
            meter.widthAnchor.constraint(equalToConstant: 220),
            meter.heightAnchor.constraint(equalToConstant: 56)
        ])
        let height = view.heightAnchor.constraint(equalToConstant: 268)
        height.priority = .defaultHigh
        NSLayoutConstraint.activate([
            height,
            status.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            status.bottomAnchor.constraint(equalTo: mic.topAnchor, constant: -6),
            mic.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            mic.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -24),
            mic.widthAnchor.constraint(equalToConstant: 112),
            mic.heightAnchor.constraint(equalTo: mic.widthAnchor),
            detail.topAnchor.constraint(equalTo: mic.bottomAnchor, constant: 6),
            detail.leadingAnchor.constraint(equalTo: status.leadingAnchor),
            detail.trailingAnchor.constraint(equalTo: status.trailingAnchor),
            detail.bottomAnchor.constraint(equalTo: globe.topAnchor),
            globe.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            globe.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4),
            delete.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            delete.bottomAnchor.constraint(equalTo: globe.bottomAnchor),
            actions.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            actions.bottomAnchor.constraint(equalTo: globe.bottomAnchor),
            actions.leadingAnchor.constraint(greaterThanOrEqualTo: globe.trailingAnchor),
            actions.trailingAnchor.constraint(lessThanOrEqualTo: delete.leadingAnchor)
        ] + [globe, delete, insert, clear, fallback].flatMap {
            let width = $0.widthAnchor.constraint(greaterThanOrEqualToConstant: 44)
            width.priority = .defaultHigh
            return [width, $0.heightAnchor.constraint(equalToConstant: 44)]
        })
        #if DEBUG || FOIL_LOCAL_HANDOFF
        // The App Store build keeps the app switch in the user's hands (4.4.1).
        let host = UIHostingController(rootView: SessionLink { [weak self] in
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
}

/// Flank the stop button so the control and its hit target never move.
final class KeyboardLevelMeter: UIView {
    private let bars = (0..<10).map { _ in UIView() }
    private var recent = [UInt8](repeating: 0, count: 5)

    init() {
        super.init(frame: .zero)
        isHidden = true
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        for (index, bar) in bars.enumerated() {
            let distance = CGFloat(70 + 9 * (index % 5))
            bar.bounds.size = CGSize(width: 5, height: 5)
            bar.center = CGPoint(x: 110 + (index < 5 ? -distance : distance), y: 28)
            bar.layer.cornerRadius = 2.5
            bar.backgroundColor = .systemRed
            addSubview(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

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
