import SwiftUI

struct DictationTrailView: View {
    private let trail = DictationTrail()
    @Environment(\.scenePhase) private var phase
    @State private var entries: [DictationTrail.Entry] = []

    var body: some View {
        List {
            Section {
                if entries.isEmpty { Text("No recent activity").foregroundStyle(.secondary) }
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.stage.rawValue)
                        HStack {
                            Text(entry.date.formatted(date: .abbreviated, time: .standard))
                            Spacer()
                            Text("#" + entry.request.uuidString.prefix(8)).monospaced()
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("Match request numbers in iPhone Dictation on your Mac. This device keeps up to 60 events without audio or text.")
            }
            if !entries.isEmpty {
                Button("Clear activity", role: .destructive) {
                    trail.clear()
                    entries = []
                }
            }
        }
        .foilForm()
        .navigationTitle("Dictation activity")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { entries = trail.entries }
        .onChange(of: phase) { _, value in
            if value == .active { entries = trail.entries }
        }
    }
}
