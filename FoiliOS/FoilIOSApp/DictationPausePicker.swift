import SwiftUI

struct DictationPausePicker: View {
    @AppStorage(DictationPause.key, store: DictationPause.store) private var pause = DictationPause.defaultChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Stop after pause") {
                Picker("", selection: $pause) {
                    ForEach(DictationPause.allCases, id: \.rawValue) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .accessibilityIdentifier("foil-dictation-pause")
            }
            Text(pause == .manual
                 ? "Tap the mic again to finish. Recording limits still apply."
                 : "Tap the mic again to finish sooner.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.thinMaterial, in: .rect(cornerRadius: 12))
    }
}
