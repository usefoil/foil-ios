import AVFoundation
import SwiftUI

@MainActor @Observable
final class KeyboardMicSession {
    private(set) var status: KeyboardMicChannel.Status?
    private(set) var notice: String?
    private(set) var starting = false
    private var practicing = false
    private(set) var practiceResult: PracticeDictation?
    private let channel: KeyboardMicChannel
    private let input: KeyboardAudioInput
    private let bridge = FoilKeyboardBridge()
    private var lastSeen = Date.distantPast
    private var started = Date.distantPast
    private var lastCommand: Date?
    private var polling: Task<Void, Never>?
    private var upload: Task<Void, Never>?
    private var transcription: TranscriptionController?

    init(channel: KeyboardMicChannel = .init(), input: KeyboardAudioInput? = nil) {
        self.channel = channel
        self.input = input ?? LiveKeyboardAudio()
    }

    func arm(provider: TranscriptionController?, pause: DictationPause = .current, practice: Bool = false,
             shortcut: SessionShortcut.Request? = nil) async {
        guard !starting, status == nil else { return }
        guard !practice || provider?.useMac == true else {
            notice = "Select your Mac to practice."
            return
        }
        starting = true
        defer { starting = false }
        if let provider, provider.useMac {
            notice = "Checking Mac over Wi-Fi…"
            do { try await provider.verifyMac() }
            catch {
                notice = nil // Connection status and recovery are shown by the active view.
                return
            }
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            notice = nil // The mic screen now shows the permission action directly.
            return
        }
        if let shortcut, SessionShortcut.shared.pending != shortcut || !shortcut.isFresh(at: Date()) {
            notice = nil
            return
        }
        guard !Task.isCancelled, UIApplication.shared.applicationState == .active else {
            notice = "Return to Foil and tap the mic again."
            return
        }
        begin(provider: provider, pause: pause, practice: practice)
    }

    func begin(provider: TranscriptionController?, pause: DictationPause = .current, practice: Bool = false, now: Date = Date()) {
        guard status == nil else { return }
        do {
            try input.activate()
            channel.close()
            practicing = practice && provider?.useMac == true
            transcription = provider
            lastCommand = nil
            notice = nil
            let state = KeyboardMicChannel.Status(session: UUID(), expires: now.addingTimeInterval(300),
                                                  usesGroq: provider?.useMac == false, usesMac: provider?.useMac == true, pause: pause, stopAfterPause: pause != .manual, heartbeat: now)
            try channel.publish(state)
            status = state
            polling = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled else { break }
                    self?.tick()
                }
            }
        } catch {
            input.deactivate()
            notice = "Couldn’t start the mic or reach the shared keyboard folder. Try again."
        }
    }

    func finishPractice() {
        practicing = false
        practiceResult = nil
    }

    func end(_ message: String = "Session ended. Microphone off.") {
        guard let status else { return }
        if practicing, let request = status.request, bridge.load().dictationID == request {
            bridge.reset()
        }
        if status.usesMac, status.phase == .recording, let request = status.request {
            DictationTrail().record(.discarded, request)
        }
        finishPractice()
        polling?.cancel()
        upload?.cancel()
        input.deactivate()
        channel.close()
        if status.phase == .processing, transcription?.macRetryURL == nil {
            transcription?.cancelKeyboardTranscription()
            bridge.reset()
        }
        self.status = nil
        transcription = nil
        notice = message
    }

    func tick(now: Date = Date()) {
        guard var state = status else { return }
        guard now < state.expires, input.running else {
            end("Session expired or interrupted. Tap the mic to restart.")
            return
        }
        do {
            if let command = channel.command(), command.sent != lastCommand, command.applies(to: state, at: now) {
                lastCommand = command.sent
                switch command.action {
                case .start:
                    state.request = command.request
                    if bridge.load().insertableTranscript() != nil {
                        state.note = "Insert or clear your last result first."
                    } else {
                        practiceResult = nil
                        try input.start(pause: state.effectivePause)
                        if state.usesMac { DictationTrail().record(.recording, command.request) }
                        lastSeen = now
                        started = now
                        state.phase = .recording
                        state.note = nil
                    }
                case .keepAlive:
                    lastSeen = now
                case .cancel, .stop:
                    let url = try input.finish()
                    if command.action == .stop, let transcription {
                        state.phase = .processing
                        upload = Task { [weak self, usesMac = state.usesMac] in
                            defer {
                                if transcription.macRetryURL != url { try? FileManager.default.removeItem(at: url) }
                            }
                            guard !Task.isCancelled else { return }
                            guard transcription.useMac == usesMac else {
                                self?.end("Transcription destination changed. Clip discarded.")
                                return
                            }
                            await transcription.transcribeLatestRecording(url, dictationID: command.request)
                            guard !Task.isCancelled else { return }
                            self?.finished(command.request)
                        }
                    } else {
                        try FileManager.default.removeItem(at: url)
                        if state.usesMac { DictationTrail().record(.discarded, command.request) }
                        state.phase = .ready
                        state.note = command.action == .cancel ? "Recording discarded." : "Test captured. Audio discarded."
                    }
                }
            }
            if state.phase == .recording && (now.timeIntervalSince(lastSeen) > 3 || now.timeIntervalSince(started) >= 90) {
                end("Keyboard disconnected or recording limit reached. Clip discarded.")
                return
            }
            state.level = state.phase == .recording ? input.level : nil
            state.pauseDetected = state.stopAfterPause && state.phase == .recording && input.pauseDetected
            if state != status || now.timeIntervalSince(state.heartbeat) >= 0.8 {
                state.heartbeat = now
                try channel.publish(state)
                status = state
            }
        } catch {
            end("Couldn’t capture audio or reach the keyboard. Tap to restart.")
        }
    }

    private func finished(_ request: UUID) {
        guard var state = status, state.request == request else { return }
        if transcription?.macRetryURL != nil {
            end("Mac unavailable. Your clip is available for retry in Foil.")
            return
        }
        if practicing {
            practiceResult = PracticeDictation(request: request, snapshot: bridge.load())
        }
        state.phase = .ready
        state.note = transcription?.recoveryMessage == nil ? nil : transcription?.status
        state.heartbeat = Date()
        do {
            try channel.publish(state)
            status = state
        } catch { end("Keyboard disconnected.") }
    }
}
