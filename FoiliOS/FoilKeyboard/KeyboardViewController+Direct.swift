import UIKit
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

extension KeyboardViewController {
    func showDirectStatus(now: Date, title: inout String, hint: inout String) -> Bool {
        mic.isHidden = true
        clear.isHidden = directID == nil
        let elapsed = now.timeIntervalSince(directSince)
        switch directPhase {
        case .loading:
            title = "Preparing microphone…"
            hint = "Mac over Wi-Fi"
        case .ready:
            title = "Tap to dictate"
            let pause = recorder?.pause ?? DictationPause.current
            hint = directMessage ?? (pause == .manual ? "Mac over Wi-Fi" : pause.hint)
        case .starting:
            title = "Starting microphone…"
            hint = "Wait for Listening before speaking."
        case .recording:
            title = "Listening"
            hint = KeyboardMicChannel.warning(until: directSince.addingTimeInterval(KeyboardMicChannel.clipLimit), at: now)
                ?? recorder?.pause.hint ?? DictationPause.current.hint
        case .finishing, .sending:
            title = "Transcribing…"
            hint = target == nil ? "Use Insert latest when ready." : "Stay in this field to insert automatically."
        }
        if (directPhase == .loading && elapsed > 6) || (directPhase == .starting && elapsed > 25)
            || (directPhase == .recording && elapsed > KeyboardMicChannel.clipLimit + 5) || (directPhase == .finishing && elapsed > 6) {
            useSession("Microphone unavailable. Start a Foil session.")
            return false
        }
        return true
    }

    func showRecorder() {
        let instance = UUID()
        recorderInstance = instance
        guard let control = KeyboardRecorder(page: recorderPage, theme: theme, receive: { [weak self] event, data in
            guard let self, self.recorderInstance == instance else { return }
            self.receiveDirect(event, data)
        }) else {
            directMac = nil
            return
        }
        recorder = control
        directPhase = .loading
        directSince = Date()
        let button = control.view
        button.translatesAutoresizingMaskIntoConstraints = false
        dictationView.addSubview(button)
        NSLayoutConstraint.activate([
            button.centerXAnchor.constraint(equalTo: mic.centerXAnchor),
            button.centerYAnchor.constraint(equalTo: mic.centerYAnchor),
            button.widthAnchor.constraint(equalTo: mic.widthAnchor),
            button.heightAnchor.constraint(equalTo: mic.heightAnchor)
        ])
    }

    func stopDirect(outcome: DictationTrail.Stage = .discarded) {
        guard recorder != nil || transfer != nil || directID != nil else { return }
        if let directID, hasFullAccess {
            DictationTrail().recordFromKeyboard(outcome, directID)
        }
        meter.display(nil)
        directID = nil
        target = nil
        directAudio = Data()
        transfer?.cancel()
        transfer = nil
        recorderInstance = nil
        recorder?.close()
        recorder = nil
    }

    @objc func selectSession() {
        guard directID == nil else { return }
        thumb.closePanel()
        useSession(nil)
        #if !DEBUG && !FOIL_LOCAL_HANDOFF
        _ = prepareSession(manual: true)
        #endif
    }

    func useSession(_ message: String?) {
        stopDirect()
        directMac = nil
        directMessage = message
        refresh()
    }

    func stillApproved(_ mac: WiFiPairing) -> Bool {
        hasFullAccess && channel.current() == nil && pairingStore.load() == mac.code
            && bridge.load().insertableTranscript() == nil
    }

    func receiveDirect(_ event: String, _ data: String) {
        guard let mac = directMac, recorder != nil else { return }
        if event == "level" {
            guard directPhase == .recording, let value = UInt8(data), value <= 12 else { return }
            meter.display(value)
            return
        }
        directSince = Date()
        switch event {
        case "ready" where directPhase == .loading:
            directPhase = .ready
        case "starting" where directPhase == .ready:
            guard stillApproved(mac) else { useSession(nil); return }
            let id = UUID()
            directID = id
            target = documentID.map { KeyboardInsertionTarget(request: id, document: $0) }
            directPhase = .starting
            directMessage = nil
        case "listening" where directPhase == .starting:
            directPhase = .recording
            if let directID { DictationTrail().recordFromKeyboard(.recording, directID) }
            meter.display(0)
        case "stopped" where directPhase == .recording:
            meter.display(nil)
            directPhase = .finishing
        case "chunk" where directPhase == .finishing, "audio" where directPhase == .finishing:
            guard data.utf8.count <= 256 * 1024,
                  let part = Data(base64Encoded: data), !part.isEmpty,
                  part.count <= WiFiPipe.maxAudio - directAudio.count
            else { useSession("Couldn’t read recording. Try again."); return }
            directAudio.append(part)
            if event == "chunk" { return }
            guard let id = directID, stillApproved(mac) else {
                useSession("Clip discarded. Check your Mac pairing.")
                return
            }
            let audio = directAudio
            directPhase = .sending
            transfer = Task { [weak self] in
                let transport = LocalMacTransport(mac: mac) { try await WiFiPipe.request($0, pairing: $1) }
                do {
                    let connection = try await transport.check(identify: false)
                    guard let self, !Task.isCancelled, self.directID == id else { return }
                    guard self.stillApproved(mac) else { self.useSession(nil); return }
                    let payload = connection.activityVersion == 1 ? try WiFiActivityFrame.tag(audio, request: id) : audio
                    DictationTrail().recordFromKeyboard(.sending, id)
                    let text = try await transport.transcribe(payload)
                    guard !Task.isCancelled, self.directID == id else { return }
                    guard self.stillApproved(mac) else { self.useSession(nil); return }
                    self.finishDirect(text, request: id)
                    self.stopDirect()
                    self.refresh()
                } catch {
                    guard let self, !Task.isCancelled, self.directID == id else { return }
                    if (error as? WiFiWireError) == .noSpeech {
                        self.directMessage = "No speech detected. Try again."
                    } else if self.stillApproved(mac),
                              (try? self.history.retain(audio, id: id, mac: mac)) == true {
                        self.directMessage = "Recording saved. Retry in Foil History."
                    } else {
                        self.directMessage = "Mac unavailable. Check Wi-Fi and try again."
                    }
                    self.stopDirect(outcome: (error as? WiFiWireError) == .noSpeech ? .noSpeech : .failed)
                    self.refresh()
                }
            }
        case "silent":
            stopDirect(outcome: .noSpeech)
            directMessage = "No speech detected. Try again."
        case "denied":
            useSession("Microphone access denied. Try a Foil session.")
            return
        default:
            useSession("Keyboard mic unavailable. Try a Foil session.")
            return
        }
        refresh()
    }

    func finishDirect(_ text: String, request: UUID) {
        guard directID == request, directPhase == .sending, hasFullAccess else { return }
        guard FoilTranscriptQuality.isAcceptable(text) else {
            directMessage = "No speech detected. Try again."
            stopDirect(outcome: .noSpeech)
            return
        }
        DictationTrail().recordFromKeyboard(.received, request)
        directID = nil
        do { try history.save(text, id: request) }
        catch { directMessage = "Couldn’t save to History." }
        guard bridge.load().insertableTranscript() == nil else { return }
        bridge.complete(transcript: text, dictationID: request)
        if let document = documentID, target?.matches(bridge.load(), document: document) == true,
           let result = bridge.consumeTranscriptForInsertion(matching: request) {
            deliverTranscript(result)
            DictationTrail().recordFromKeyboard(.insertion, request)
        }
        target = nil
    }
}
