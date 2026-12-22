import AVFoundation
import SwiftUI
import UIKit

/// The setup action requests access without opening the audio engine.
/// After a denial, iOS requires a change in the app's Settings page.
struct FoilAccessView: View {
    @Binding var microphone: FoilMicrophoneSetupState
    var showSettings = false
    @State private var requesting = false

    var body: some View {
        VStack(alignment: showSettings ? .leading : .center, spacing: 10) {
            switch microphone {
            case .needsPrompt:
                Button("Allow microphone", systemImage: "mic", action: request)
                    .buttonStyle(.bordered)
                    .disabled(requesting)
                    .accessibilityIdentifier("foil-request-microphone")
                Text("Allowing access won’t start recording.")
                    .font(.footnote).foregroundStyle(.secondary)
            case .blocked, .unavailable:
                Label("Turn on Microphone in Foil Settings.", systemImage: "mic.slash")
                    .font(.callout.weight(.medium))
            case .allowed:
                if showSettings {
                    Label("Microphone allowed", systemImage: "checkmark.circle")
                }
            }
            if showSettings || microphone.needsSettings {
                FoilSettingsLink()
            }
            if showSettings {
                Text("Under **Keyboards**, turn on **Foil Keyboard** and **Allow Full Access**.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func request() {
        guard !requesting else { return }
        requesting = true
        Task {
            microphone = await microphone.requestIfNeeded()
            requesting = false
        }
    }
}

extension FoilMicrophoneSetupState {
    var needsSettings: Bool { self == .blocked || self == .unavailable }

    func requestIfNeeded(
        request: () async -> Bool = { await AVAudioApplication.requestRecordPermission() }
    ) async -> Self {
        guard self == .needsPrompt else { return self }
        return await request() ? .allowed : .blocked
    }
}

struct FoilSettingsLink: View {
    var body: some View {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            Link(destination: url) {
                Label("Open Foil Settings", systemImage: "gearshape")
            }
            .accessibilityIdentifier("foil-open-settings")
        }
    }
}
