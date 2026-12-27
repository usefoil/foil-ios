import SwiftUI

struct DictationPausePicker: View {
    @AppStorage(DictationPause.key, store: DictationPause.store) private var pause = DictationPause.defaultChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DictationPauseRow()
            Text(pause == .manual
                 ? "Tap again to finish. Foil stops automatically at 10 minutes."
                 : "Tap again to finish sooner. Each recording lasts up to 10 minutes.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.thinMaterial, in: .rect(cornerRadius: 12))
    }
}

struct DictationPauseRow: View {
    @AppStorage(DictationPause.key, store: DictationPause.store) private var pause = DictationPause.defaultChoice

    var body: some View {
        Picker(selection: $pause) {
            ForEach(DictationPause.allCases, id: \.rawValue) { choice in
                Text(choice.title).tag(choice)
            }
        } label: {
            Label("Stop after pause", systemImage: "pause.circle")
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("foil-dictation-pause")
    }
}
