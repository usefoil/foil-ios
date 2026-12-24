import SwiftUI

/// Local dictation has one home, from the first scan through everyday use.
/// Opening this view never starts capture or grants the keyboard a pairing.
struct MacSetupView: View {
    @ObservedObject var provider: TranscriptionController
    let session: KeyboardMicSession
    @Binding var microphone: FoilMicrophoneSetupState
    let health: FoilKeyboardHealthReport
    let receipt: FoilKeyboardStorageReport
    let pending: Bool
    let busy: Bool
    @Binding var preferSessions: Bool

    @AppStorage(DictationPause.key, store: DictationPause.store) private var pause = DictationPause.defaultChoice
    @State private var enabling = false
    @State private var field = ""
    @State private var opened = Date()
    @State private var previousInsert: UUID?
    @FocusState private var focused: Bool
    @Environment(\.scenePhase) private var scenePhase

    private var stage: MacSetupStage {
        let direct = provider.directEnabled || preferSessions || session.status != nil || session.starting
        return MacSetupStage.resolve(paired: provider.mac != nil, connected: provider.verifiedMac != nil,
                              microphone: microphone, direct: direct,
                              editing: focused, access: health.fullAccessState)
    }

    private var inserted: Bool {
        PracticeDictation.hasNewInsertion(field: field, receipt: receipt, since: opened, previous: previousInsert)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !focused {
                header
            }
            switch stage {
            case .pair:
                MacPairingView(transcription: provider)
            case .reconnect:
                reconnect
            case .permission:
                permission
            case .keyboard, .dictate:
                if busy {
                    Text("Finish your recording first.")
                } else {
                    if stage == .keyboard && !focused {
                        Text("In Settings, tap **Keyboards**. Turn on **Foil Keyboard** and **Allow Full Access**.")
                        Text("Full Access lets Foil and its keyboard share dictation commands and text.")
                            .font(.callout).foregroundStyle(.secondary)
                        FoilSettingsLink().buttonStyle(.borderedProminent).controlSize(.large)
                    }
                    if session.status != nil || session.starting || needsSession {
                        sessionControls
                    }
                    practice
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: focused) { _, active in
            if active && field.isEmpty { beginAttempt() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { clearPractice() }
        }
        .onChange(of: provider.mac) { _, _ in clearPractice() }
        .onChange(of: provider.directEnabled) { _, _ in clearPractice() }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = false }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let mac = provider.verifiedMac {
                Label("Connected to \(mac.summary)", systemImage: "desktopcomputer")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("mac-connected")
            } else if stage == .pair {
                Image(systemName: "qrcode.viewfinder")
                    .font(.largeTitle).foregroundStyle(.tint).accessibilityHidden(true)
            }
            Text(stage.title).font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder private var reconnect: some View {
        if !provider.connectionFailed {
            ProgressView("Checking Wi-Fi…")
        } else {
            Text("Keep both devices on the same Wi-Fi. On your Mac, open **Foil → iPhone Dictation** and turn on **Allow iPhone connections**.")
            Button("Try again", systemImage: "arrow.clockwise") {
                Task { try? await provider.verifyMac() }
            }
            .buttonStyle(.borderedProminent)
            .disabled(provider.checkingMac)
            .accessibilityIdentifier("setup-check-mac")
            Text("Foil retries automatically. Check **Local Network** in Settings if needed.")
                .font(.callout).foregroundStyle(.secondary)
            FoilSettingsLink()
        }
    }

    @ViewBuilder private var permission: some View {
        if microphone.needsSettings || preferSessions || provider.directEnabled {
            FoilAccessView(microphone: $microphone)
        } else {
            Text("Let Foil Keyboard use your mic and Mac pairing. Audio goes to your Mac over encrypted Wi-Fi.")
            Button("Enable one-tap dictation", systemImage: "mic.fill", action: enableKeyboard)
                .buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(enabling || busy)
                .accessibilityIdentifier("setup-enable-keyboard")
            Button("Use five-minute sessions instead") { preferSessions = true }
                .disabled(enabling || busy)
            if let error = provider.directError { Text(error).foregroundStyle(.red) }
        }
    }

    private func enableKeyboard() {
        guard !enabling, let paired = provider.mac else { return }
        enabling = true
        Task {
            defer { enabling = false }
            microphone = await microphone.requestIfNeeded()
            guard microphone == .allowed, provider.mac == paired, provider.useMac else { return }
            provider.setDirectEnabled(true)
        }
    }

    @ViewBuilder private var sessionControls: some View {
        if let state = session.status {
            Label(state.phase == .recording ? "Listening" : (state.phase == .processing ? "Transcribing…" : "Keyboard ready"),
                  systemImage: state.phase == .recording ? "waveform" : "checkmark.circle.fill")
                .accessibilityIdentifier("setup-session-ready")
            if state.phase == .recording { AudioLevelBars(level: state.level ?? 0) }
            Button(role: .destructive) { session.end() } label: {
                Text("Turn off mic")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("setup-end-session")
            if let warning = KeyboardMicChannel.warning(until: state.recordingDeadline, at: Date()) {
                Text(warning).foregroundStyle(.orange)
            } else if let note = state.note { Text(note) }
        } else {
            Text("Start within five minutes. Dictate for up to ten minutes at a time.")
                .font(.callout)
            Button("Start here instead", systemImage: "mic.fill") {
                Task { await session.arm(provider: provider) }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .accessibilityIdentifier("setup-start-session")
            .disabled(session.starting || provider.checkingMac || pending)
            if let note = session.notice { Text(note).font(.callout) }
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 14) {
            if pending {
                Text("Tap the field, then **Insert latest** on Foil Keyboard.")
            } else if inserted {
                Label("Text inserted", systemImage: "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(.green)
                    .accessibilityIdentifier("setup-inserted")
            } else if needsSession {
                Text("Try it here or in another app.")
            } else if focused && PracticeDictation.checkedKeyboard(health, since: opened) {
                Text("Tap the mic, wait for **Listening**, then speak. \(pause.hint).")
            } else {
                if stage == .keyboard {
                    Text("Return here and tap the field. Hold the globe or smiley and choose **Foil Keyboard**.")
                } else {
                    Text("In a text field, hold the globe or smiley and choose **Foil Keyboard**.")
                    Label(pause == .manual ? "Tap to speak. Tap again to finish." : "Tap the mic, speak, then pause.", systemImage: "mic.fill")
                        .font(.headline)
                }
            }
            TextField("Try dictation here", text: $field, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(2...4)
                .autocorrectionDisabled().focused($focused)
                .accessibilityIdentifier("setup-practice-field")
                .privacySensitive()
            if !field.isEmpty {
                Button("Clear text") {
                    field = ""
                    beginAttempt()
                    focused = true
                }
            }
            if focused && !PracticeDictation.checkedKeyboard(health, since: opened) {
                FoilSettingsLink()
            }
        }
        .padding(16)
        .background(.thinMaterial, in: .rect(cornerRadius: 18))
    }

    private var needsSession: Bool {
        stage == .dictate && !provider.directEnabled && session.status == nil
    }

    private func beginAttempt() {
        previousInsert = receipt.consumedDictationID
        opened = Date()
    }

    private func clearPractice() {
        focused = false
        field = ""
        beginAttempt()
    }
}
