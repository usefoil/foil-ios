import SwiftUI

struct HistoryRow: View {
    @Environment(\.foilFinish) private var finish
    let entry: DictationHistory.Entry
    let recovered: Bool
    let copied: Bool
    let selected: Bool
    let split: Bool
    let copy: () -> Void
    let open: () -> Void

    var body: some View {
        HStack {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 5) {
                    if recovered {
                        Label("Recovered", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.tint)
                    }
                    Text(entry.text).lineLimit(3).foregroundStyle(.primary).privacySensitive()
                    Text(entry.date, style: .time).font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            if !split {
                Button(action: copy) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(finish.actionText)
                        .background { FinishSurface(finish: finish, action: true).clipShape(Circle()) }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.borderless).accessibilityLabel(copied ? "Copied" : "Copy text")
            }
        }.padding(.vertical, 5)
            .listRowBackground(Color(uiColor: selected ? Studio.mist : Studio.surface))
    }
}
