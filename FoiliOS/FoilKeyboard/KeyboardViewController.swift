import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

class KeyboardViewController: UIInputViewController {
    let thumb = ThumbControls()
    let bridge = FoilKeyboardBridge()
    var history = DictationHistory.shared
    var pairingStore = FoilKeychainItem.keyboardMac
    let channel = KeyboardMicChannel()
    let status = UILabel()
    let detail = UILabel()
    let mic = UIButton(type: .system)
    let meter = KeyboardLevelMeter()
    let insert = UIButton(type: .system)
    let clear = UIButton(type: .custom)
    let globe = UIButton(type: .system)
    let delete = UIButton(type: .system)
    static let inputHeight: CGFloat = 240
    private var awaitingInputBounds = false
    private var refreshTimer: Timer?
    private var pending: KeyboardMicChannel.Command?
    private var pendingUsesMac = false
    var target: KeyboardInsertionTarget?
    private var lastPulse = Date.distantPast
    private var lastHealth = Date.distantPast
    private var lastSnapshot: FoilKeyboardSnapshot?
    private var lastAccess: Bool?
    private var localError: String?
    private var sessionRequest: KeyboardMicChannel.SessionRequest?
    let fallback = UIButton(type: .system)
    let typingKeys = TypingKeys()
    let dictationView = UIView()
    let typeButton = UIButton(type: .system)
    var prefersTyping = false
    var directMessage: String?
    var recorder: KeyboardRecorder?
    var recorderInstance: UUID?
    var directMac: WiFiPairing?
    enum DirectPhase { case loading, ready, starting, recording, finishing, sending }
    var directPhase = DirectPhase.loading
    var directSince = Date()
    var directID: UUID?
    var directAudio = Data()
    var transfer: Task<Void, Never>?
    #if DEBUG || FOIL_LOCAL_HANDOFF
    var sessionLink: UIView?
    #endif

    override func viewDidLoad() {
        super.viewDidLoad()
        inputView?.allowsSelfSizing = true
        preferredContentSize = CGSize(width: view.bounds.width, height: Self.inputHeight)
        configureControls()
        layoutKeyboard()
        configureTyping()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        prepareInputMode(returnKey: textDocumentProxy.returnKeyType)
        directMessage = nil
        lastHealth = .distantPast
        preparePresentation()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if refreshTimer == nil { preparePresentation() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Safari can begin dismissing the full-screen placeholder, then
        // resize it into the live keyboard without another appearance.
        guard awaitingInputBounds, view.bounds.height > 0, view.bounds.height <= Self.inputHeight,
              view.window?.windowScene?.activationState == .foregroundActive else { return }
        preparePresentation()
    }

    private func preparePresentation() {
        awaitingInputBounds = false
        globe.isHidden = !needsInputModeSwitchKey
        restoreLayout()
        directMac = nil
        if hasFullAccess, let saved = pairingStore.load() {
            directMac = try? WiFiPairing(code: saved)
        }
        refresh()
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        awaitingInputBounds = view.bounds.height > Self.inputHeight && refreshTimer != nil
        endPresentation()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        awaitingInputBounds = false
        if refreshTimer != nil { endPresentation() }
    }

    private func endPresentation() {
        thumb.reset()
        // Dismissal can cancel an upload after the user finished speaking.
        // Never save a partial recording or an explicit Discard.
        if directPhase == .sending, let id = directID, let mac = directMac, stillApproved(mac),
           (try? history.retain(directAudio, id: id, mac: mac)) == true {
            stopDirect(outcome: .cancelled)
        } else {
            stopDirect()
        }
        directMac = nil
        meter.display(nil)
        refreshTimer?.invalidate()
        refreshTimer = nil
        if hasFullAccess, let command = pending, command.action == .start {
            try? channel.send(.init(action: .cancel, session: command.session, request: command.request))
        }
        pending = nil
        target = nil
        localError = nil
    }

    override func textWillChange(_ textInput: UITextInput?) {
        super.textWillChange(textInput)
        target = nil
    }

    override func selectionWillChange(_ textInput: UITextInput?) {
        super.selectionWillChange(textInput)
        target = nil
    }

    // An unattached proxy may return nil despite the nonoptional Swift UUID.
    // Read the Objective-C property as nullable and fall back to manual insertion.
    var documentID: UUID? {
        (textDocumentProxy as? NSObject)?.value(forKey: #keyPath(UITextDocumentProxy.documentIdentifier)) as? UUID
    }

    func prepareSession(manual: Bool) -> KeyboardMicChannel.SessionRequest? {
        #if !DEBUG && !FOIL_LOCAL_HANDOFF
        guard manual else { return nil }
        #endif
        guard hasFullAccess, channel.current() == nil, pending == nil,
              bridge.load().insertableTranscript() == nil else { return nil }
        target = nil
        sessionRequest = try? channel.requestSession(manual: manual)
        localError = sessionRequest == nil ? "Can’t reach Foil. Check Full Access." : nil
        refresh()
        return sessionRequest
    }

    func cancelHandoff() {
        if let sessionRequest, hasFullAccess { channel.cancelSessionRequest(sessionRequest) }
        sessionRequest = nil
    }

    @objc func tapMic() {
        guard hasFullAccess else { refresh(); return }
        if sessionRequest != nil { cancelHandoff(); refresh(); return }
        guard let state = channel.current() else {
            _ = prepareSession(manual: true)
            return
        }
        let command: KeyboardMicChannel.Command
        switch state.phase {
        case .ready:
            guard pending == nil, bridge.load().insertableTranscript() == nil else { return }
            command = .init(action: .start, session: state.session, request: UUID())
            target = documentID.map { KeyboardInsertionTarget(request: command.request, document: $0) }
        case .recording:
            guard let request = state.request, pending?.action == .start, pending?.request == request else { return }
            command = .init(action: .stop, session: state.session, request: request)
        case .processing: return
        }
        do {
            try channel.send(command)
            pending = command
            pendingUsesMac = state.usesMac
            localError = nil
        } catch {
            target = nil
            localError = "Can’t reach Foil. Check Full Access."
        }
        refresh()
    }

    func deliver(_ text: String) {
        textDocumentProxy.insertText(text)
    }

    @objc func insertLatest() {
        guard hasFullAccess, bridge.load().insertableTranscript() != nil else { return }
        target = nil
        if let transcript = bridge.consumeTranscriptForInsertion() { deliverTranscript(transcript) }
        refresh()
    }

    @objc func clearLatest() {
        guard hasFullAccess else { return }
        if directID != nil {
            stopDirect()
            directMessage = "Discarded"
            refresh()
            return
        }
        target = nil
        if let command = pending, command.action == .start {
            let cancel = KeyboardMicChannel.Command(action: .cancel, session: command.session, request: command.request)
            try? channel.send(cancel)
            pending = cancel
        } else {
            bridge.reset()
        }
        refresh()
    }

    func refresh() {
        let now = Date()
        let access = hasFullAccess
        if !access { thumb.reset() }
        let state = access ? channel.current(at: now) : nil
        var snapshot = access ? bridge.load() : .initial
        if let command = pending {
            // A timed finish may close an expired standby session before our next
            // refresh. Only the original request in the unchanged field may insert.
            let sameRequest = state?.session == command.session && state?.request == command.request
            if command.action != .cancel, snapshot.dictationID == command.request,
               snapshot.insertableTranscript() != nil, state == nil || (sameRequest && state?.phase == .ready) {
                pending = nil
                if let target, let documentID, target.matches(snapshot, document: documentID),
                   let text = bridge.consumeTranscriptForInsertion(matching: target.request) {
                    deliverTranscript(text)
                    if pendingUsesMac { DictationTrail().recordFromKeyboard(.insertion, target.request) }
                    snapshot = bridge.load()
                }
                target = nil
            } else if let state, sameRequest {
                if target?.document != documentID { target = nil }
                // The visible keyboard must still own this request before a pause
                // can trigger the same stop and delivery path as a manual tap.
                if state.phase == .recording && command.action == .start && state.stopAfterPause && state.pauseDetected {
                    let stop = KeyboardMicChannel.Command(action: .stop, session: state.session, request: command.request)
                    if (try? channel.send(stop)) != nil { pending = stop }
                } else if state.phase == .recording && command.action == .start && now.timeIntervalSince(lastPulse) > 0.6 {
                    try? channel.send(.init(action: .keepAlive, session: state.session, request: command.request))
                    lastPulse = now
                }
                if state.phase == .ready {
                    pending = nil
                    target = nil
                }
            } else if state?.session != command.session || now.timeIntervalSince(command.sent) >= 2 {
                pending = nil
                target = nil
                localError = "Session ended. Tap the mic to restart."
            }
        }
        if access && (lastAccess != access || snapshot.phase != lastSnapshot?.phase || now.timeIntervalSince(lastHealth) >= 10) {
            bridge.recordKeyboardHealth(fullAccessEnabled: true, snapshot: snapshot)
            lastHealth = now
        }
        lastAccess = access
        lastSnapshot = snapshot
        let ready = snapshot.insertableTranscript() != nil
        insert.isHidden = !ready
        let recording = state?.phase == .recording
        var canCancel = recording && pending?.action == .start
        canCancel = canCancel || directID != nil
        let clearTitle = canCancel ? "Discard" : "Clear"
        if clear.currentTitle != clearTitle { clear.setTitle(clearTitle, for: .normal) }
        clear.isHidden = !canCancel && !ready
        let available = access && state == nil && !ready && pending == nil
        if let request = sessionRequest, !available || !channel.isPending(request, at: now) { sessionRequest = nil }
        var title = "Start dictation"
        var hint = localError ?? "Tap the mic, then switch to Foil. You’ll have 5 minutes to start."
        var enabled = available
        if directID != nil, target?.document != documentID { target = nil }
        if !available { stopDirect() }
        if available, !prefersTyping, directMac != nil, recorder == nil, transfer == nil, sessionRequest == nil { showRecorder() }
        let direct = recorder != nil || transfer != nil
        fallback.isHidden = !direct || directID != nil
        #if DEBUG || FOIL_LOCAL_HANDOFF
        let linkVisible = available && !direct && sessionRequest == nil
        sessionLink?.isHidden = !linkVisible
        mic.isHidden = linkVisible
        if linkVisible { hint = "Tap to open Foil. You’ll have 5 minutes to start." }
        #else
        mic.isHidden = direct
        #endif
        if direct {
            let idle = directPhase == .ready
            thumb.update(at: now, since: directPhase == .recording ? directSince : nil, editing: idle, canOpen: idle && !prefersTyping)
            updateTyping(access: access, canToggle: idle)
            guard showDirectStatus(now: now, title: &title, hint: &hint) else { return }
            status.text = title
            detail.text = idle ? thumb.notice?.text ?? hint : hint
            return
        }
        meter.display(recording ? state?.level : nil)
        let idle = available || (state?.phase == .ready && pending == nil && !ready)
        let start = recording ? state?.recordingDeadline?.addingTimeInterval(-KeyboardMicChannel.clipLimit) : nil
        thumb.update(at: now, since: start, editing: idle, canOpen: idle && !prefersTyping && sessionRequest == nil)
        updateTyping(access: access, canToggle: idle)
        if !access {
            title = "Full Access required"
            hint = "Enable Allow Full Access in Keyboard settings."
        } else if ready {
            title = "Transcript ready"
            hint = "Tap Insert latest in the intended field."
        } else if let state {
            let route = state.usesMac ? "Mac over Wi-Fi" : (state.usesGroq ? "Groq" : "Mic test · No upload")
            switch state.phase {
            case .ready:
                enabled = pending == nil
                title = enabled ? ((state.usesGroq || state.usesMac) ? "Tap to dictate" : "Tap to test mic") : "Starting…"
                hint = localError ?? state.note ?? (state.usesMac && state.stopAfterPause ? state.finishHint : route)
            case .recording:
                enabled = pending?.action == .start && pending?.request == state.request
                title = enabled ? "Listening" : "Stopping…"
                hint = enabled ? (KeyboardMicChannel.warning(until: state.recordingDeadline, at: now) ?? state.finishHint) : route
            case .processing:
                title = "Transcribing…"
                hint = target == nil ? "Use Insert latest when ready." : "Stay in this field to insert automatically."
            }
        } else if let sessionRequest {
            title = sessionRequest.manual ? "Switch to Foil" : "Opening Foil…"
            hint = sessionRequest.manual ? "The mic starts automatically. Tap again to cancel." : "Return when ready. Tap again to cancel."
        } else if let directMessage {
            hint = directMessage
        }
        status.text = title
        detail.text = idle && sessionRequest == nil ? thumb.notice?.text ?? hint : hint
        mic.isEnabled = enabled
        mic.accessibilityLabel = sessionRequest != nil ? "Cancel start" : (recording ? "Stop recording" : title)
        mic.accessibilityHint = hint
        let tint: UIColor = recording ? .systemRed : (enabled ? Studio.teal : .systemGray)
        mic.backgroundColor = tint
        mic.tintColor = enabled && !recording && sessionRequest == nil ? Studio.gold : .white
        let symbol = sessionRequest != nil ? "xmark" : recording ? "stop.fill" : (state?.phase == .processing ? "waveform" : "mic.fill")
        mic.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 32)), for: .normal)
    }
}
