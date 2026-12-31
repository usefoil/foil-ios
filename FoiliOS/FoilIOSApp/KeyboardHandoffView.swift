import SwiftUI

struct AudioLevelBars: View {
    let level: UInt8
    var onHeader = false
    @Environment(\.foilFinish) private var finish
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<5, id: \.self) { index in
                Capsule().frame(width: 5, height: MicLevel.height(reduced ? 5 : level, index: index))
            }
        }
        .foregroundStyle(onHeader ? finish.headerText : finish.accent)
        .opacity(0.55 + Double(min(12, level)) * 0.0375)
        .frame(height: 46)
        .animation(reduced ? nil : .easeOut(duration: 0.13), value: level)
        .accessibilityHidden(true)
    }
}

struct EndKeyboardSessionButton: View {
    let session: KeyboardMicSession

    var body: some View {
        Button("Turn off mic", systemImage: "stop.fill", role: .destructive) { session.end() }
            .buttonStyle(FinishAction())
            .accessibilityIdentifier("setup-end-session")
    }
}

struct KeyboardHandoffView: View {
    @Environment(\.foilFinish) private var finish
    let session: KeyboardMicSession
    private var recording: Bool { session.status?.phase == .recording }
    private var processing: Bool { session.status?.phase == .processing }
    private var ready: Bool { session.status?.phase == .ready }

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            ZStack {
                FinishSurface(finish: finish).clipShape(Circle())
                if recording {
                    AudioLevelBars(level: session.status?.level ?? 0, onHeader: true)
                } else if ready {
                    Image(systemName: "mic.fill").font(.system(size: 48, weight: .medium))
                        .foregroundStyle(finish.headerText)
                } else {
                    ProgressView().controlSize(.large).tint(finish.headerText)
                }
            }
            .frame(width: 112, height: 112)
            .accessibilityHidden(true)
            if ready {
                Text("Mic ready").font(.largeTitle.bold())
                    .accessibilityIdentifier("setup-session-ready")
                Text("Swipe right along the bottom edge to go back. Then tap the mic to speak.")
                    .font(.title3).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "hand.draw").font(.title).foregroundStyle(.primary)
                    .accessibilityHidden(true)
            } else {
                Text(recording ? "Listening" : processing ? "Transcribing…" : "Getting ready…")
                    .font(.title.bold())
                if let warning = KeyboardMicChannel.warning(until: session.status?.recordingDeadline, at: Date()) {
                    Text(warning).foregroundStyle(.orange)
                }
            }
            Spacer()
            if session.status != nil {
                EndKeyboardSessionButton(session: session).controlSize(.large)
            }
        }
        .multilineTextAlignment(.center)
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}
