import AVFoundation
import SwiftUI

struct KeyboardMicView: View {
    @Environment(\.foilFinish) private var finish
    let session: KeyboardMicSession
    @Binding var microphone: FoilMicrophoneSetupState
    @Environment(\.openURL) private var openURL
    let provider: TranscriptionController?
    let blocked: Bool
    @State private var useGroq = false

    private var onMac: Bool { session.status?.usesMac ?? (provider?.useMac == true) }
    private var sending: Bool { session.status?.usesGroq ?? (provider != nil && useGroq) }
    private var active: Bool { session.status != nil }
    private var title: String {
        switch session.status?.phase {
        case .recording: "Recording"
        case .processing: "Transcribing"
        case .ready: "Keyboard ready"
        case nil: microphone.needsSettings ? "Microphone access needed" : (session.starting ? "Starting…" : "Start keyboard session")
        }
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 12)
            if onMac, provider?.checkingMac == true && !session.starting && provider?.verifiedMac == nil && provider?.connectionFailed == false {
                ProgressView("Checking your Mac…")
            } else if onMac, provider?.connectionFailed == true {
                Label("Reconnecting to your Mac. Check Wi-Fi and Allow iPhone connections on your Mac.", systemImage: "wifi.exclamationmark")
                    .font(.callout)
            } else if onMac, let connection = provider?.verifiedMac {
                Label(connection.summary, systemImage: "desktopcomputer")
                    .font(.subheadline.weight(.medium))
            }
            Text(title).font(.title2.bold())
            Button {
                if active { session.end() }
                else if microphone.needsSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                } else {
                    Task {
                        await session.arm(provider: (onMac || sending) ? provider : nil)
                        microphone = FoilContentPresentationSupport.microphoneSetupState
                    }
                }
            } label: {
                Label(active ? "End session" : (microphone.needsSettings ? "Open Foil Settings" : "Start keyboard session"),
                      systemImage: active ? "stop.fill" : (microphone.needsSettings ? "mic.slash.fill" : "mic.fill"))
                    .labelStyle(.iconOnly)
                    .font(.system(size: 60, weight: .medium))
                    .foregroundStyle(active ? Color.white : finish.actionText)
                    .frame(width: 154, height: 154)
                    .background {
                        if active { Circle().fill(Color(uiColor: FoilTheme.color(0xBD2633))) }
                        else { FinishSurface(finish: finish, action: true).clipShape(Circle()) }
                    }
                    .overlay { if finish != .system { Circle().strokeBorder(Color(uiColor: FoilTheme.inkColor)) } }
                    .background { FinishSurface(finish: finish).clipShape(Circle()).padding(-12) }
                    .padding(12)
            }
            .buttonStyle(.plain)
            .disabled(session.starting || (!active && (blocked || provider?.checkingMac == true)))
            .accessibilityIdentifier("foil-session-toggle")

            if !active && !session.starting && microphone != .allowed {
                FoilAccessView(microphone: $microphone)
            }
            if let state = session.status {
                if state.phase == .recording { AudioLevelBars(level: state.level ?? 0) }
                Text(KeyboardMicChannel.warning(until: state.recordingDeadline, at: Date()) ?? state.note ?? (state.stopAfterPause
                    ? "Tap the Foil keyboard mic and speak. Pause to finish, or tap stop."
                    : "Switch to a text field, select Foil Keyboard and tap the mic. Tap again to stop."))
            } else if blocked {
                Text("Finish the current recording or insert or clear the last transcript first.")
            } else {
                Text("Start a dictation within five minutes. Each recording can last up to ten minutes. Audio between dictations is discarded.")
                DictationPausePicker()
                if provider != nil && !onMac {
                    Toggle("Transcribe with Groq", isOn: $useGroq)
                        .tint(finish.switchTint)
                        .padding().background(.thinMaterial, in: .rect(cornerRadius: 18))
                }
            }
            Label(onMac ? "Encrypted Wi-Fi to your Mac. Local Whisper only." :
                    (sending ? "Stopped clips go to Groq for transcription." : "Mic test only. Clips are discarded without upload or transcription."),
                  systemImage: onMac ? "desktopcomputer" : (sending ? "icloud.and.arrow.up" : "lock.fill"))
                .font(.callout).foregroundStyle(.secondary)
            if let notice = session.notice, !microphone.needsSettings {
                Text(notice).font(.callout.bold())
            }
            Spacer(minLength: 12)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
    }
}
