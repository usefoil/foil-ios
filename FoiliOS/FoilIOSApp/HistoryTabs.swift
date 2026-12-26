import SwiftUI

struct HistoryTabs: View {
    @ObservedObject var provider: TranscriptionController
    let snapshot: FoilKeyboardSnapshot
    let setup: () -> Void
    let tools: () -> Void

    private enum Page: Hashable { case history, settings, search }
    private enum Sheet: Identifiable {
        case transcript(DictationHistory.Entry, pending: Bool)
        case recovery(DictationHistory.Clip)
        var id: UUID {
            switch self {
            case .transcript(let entry, _): entry.id
            case .recovery(let clip): clip.id
            }
        }
    }

    @Environment(\.colorScheme) private var appearance
    @Environment(\.scenePhase) private var phase
    @AppStorage("foil.dismissedInsertion") private var dismissed = ""
    @State private var page = Page.history
    @State private var sheet: Sheet?
    @State private var contents = DictationHistory.Contents()
    @State private var preferences = DictationHistory.Preferences()
    @State private var query = ""
    @State private var clearing = false
    @State private var loading: Task<Void, Never>?
    @State private var storageError = false
    @State private var copied: UUID?
    private var store: DictationHistory { provider.history }

    var body: some View {
        tabs
            .tint(appearance == .dark ? .mint : Color(red: 0, green: 0.44, blue: 0.4))
            .sheet(item: $sheet) { selection in
                switch selection {
                case .transcript(let entry, let pending):
                    TranscriptSheet(entry: entry, pending: pending, copy: { copy(entry) },
                        keep: { dismissed = entry.id.uuidString },
                        delete: { try store.delete(entry.id); reload() })
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                case .recovery(let clip):
                    RecoverySheet(provider: provider, clip: clip, refresh: reload)
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                }
            }
            .task(id: phase) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    reload()
                    try? await Task.sleep(for: .seconds(60))
                }
            }
            .onDisappear { loading?.cancel() }
            .onChange(of: snapshot.dictationID) { _, _ in if phase == .active { reload() } }
            .task(id: copied) {
                guard copied != nil else { return }
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { copied = nil }
            }
            .alert("Couldn’t update History", isPresented: $storageError) {
                Button("Try again") { reload() }
                Button("Cancel", role: .cancel) {}
            }
    }

    @ViewBuilder private var tabs: some View {
        if #available(iOS 18, *) {
            TabView(selection: $page) {
                Tab("History", systemImage: "clock", value: Page.history) { history }
                Tab("Settings", systemImage: "gearshape", value: Page.settings) { settings }
                Tab(value: Page.search, role: .search) { search }
            }
        } else {
            TabView(selection: $page) {
                history.tabItem { Label("History", systemImage: "clock") }.tag(Page.history)
                settings.tabItem { Label("Settings", systemImage: "gearshape") }.tag(Page.settings)
                search.tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(Page.search)
            }
        }
    }

    private var connected: Bool { provider.verifiedMac != nil && provider.useMac }

    private var history: some View {
        NavigationStack {
            transcriptList(contents.entries)
                .navigationTitle("History")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: setup) {
                            HStack {
                                Circle().fill(connected ? Color.green : .orange).frame(width: 8, height: 8)
                                Text(provider.useMac ? (connected ? "Connected" : provider.mac == nil ? "Set up" : "Offline") : "Setup")
                                    .font(.subheadline)
                            }
                        }
                    }
                }
                .safeAreaInset(edge: .bottom) { recovery }
        }
    }

    private var search: some View {
        NavigationStack {
            transcriptList(contents.entries.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) })
                .navigationTitle("Search")
                .searchable(text: $query, prompt: "Search history")
        }
    }

    private func transcriptList(_ rows: [DictationHistory.Entry]) -> some View {
        let groups = Dictionary(grouping: rows) { Calendar.current.startOfDay(for: $0.date) }
        return List {
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                Section(dayLabel(day)) {
                    ForEach(groups[day] ?? []) { entry in
                        HStack {
                            Button { sheet = .transcript(entry, pending: false) } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(entry.text).lineLimit(3).foregroundStyle(.primary)
                                    Text(entry.date, style: .time).font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button { copy(entry) } label: {
                                Image(systemName: copied == entry.id ? "checkmark" : "doc.on.doc")
                                    .contentTransition(.symbolEffect(.replace))
                                    .frame(width: 44, height: 44)
                            }.buttonStyle(.borderless).accessibilityLabel(copied == entry.id ? "Copied" : "Copy text")
                        }.padding(.vertical, 5)
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if rows.isEmpty {
                if page == .search && !query.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ContentUnavailableView {
                        Label("No dictations yet", systemImage: "waveform")
                    } description: {
                        Text("Dictate with Foil Keyboard to save transcripts on this iPhone.")
                    } actions: {
                        Button("Set up keyboard", action: setup).buttonStyle(.borderedProminent)
                    }
                }
            }
        }
    }

    private func dayLabel(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(date: .abbreviated, time: .omitted)
    }

    @ViewBuilder private var recovery: some View {
        // A clip tied to an old pairing must not block another Mac's retry.
        if let clip = contents.clips.first(where: { $0.matches(provider.mac) }) ?? contents.clips.first {
            recoveryButton(!clip.matches(provider.mac) ? "Recording saved" : connected ? "Transcription failed" : "Mac disconnected",
                           detail: contents.clips.count == 1 ? clip.date.formatted(date: .abbreviated, time: .shortened) : "\(contents.clips.count) recordings saved",
                           action: "Recover") { sheet = .recovery(clip) }
        } else if let id = snapshot.dictationID, snapshot.phase == .complete, id.uuidString != dismissed,
                  let entry = contents.entries.first(where: { $0.id == id }) {
            recoveryButton("Ready to copy", detail: "Transcript saved", action: "Review") {
                sheet = .transcript(entry, pending: true)
            }
        }
    }

    private func recoveryButton(_ title: String, detail: String, action: String,
                                perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).font(.title2)
                VStack(alignment: .leading) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text(action).font(.callout.weight(.semibold)).foregroundStyle(.tint)
            }
            .padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.09), radius: 7)
        }.buttonStyle(.plain).padding(.horizontal).padding(.bottom, 6)
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    Button("Keyboard setup", systemImage: "keyboard", action: setup)
                    Button("Setup & tools", systemImage: "wrench.and.screwdriver", action: tools)
                }
                Section {
                    Picker("Keep transcripts", selection: Binding(get: { preferences.days }, set: { days in
                        var updated = preferences
                        updated.days = days
                        configure(updated)
                    })) {
                        Text("1 day").tag(1)
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                        Text("Forever").tag(0)
                    }
                    Button("Clear history", role: .destructive) { clearing = true }
                        .disabled(contents.entries.isEmpty)
                        .confirmationDialog("Delete all saved transcripts on this iPhone?", isPresented: $clearing, titleVisibility: .visible) {
                            Button("Clear history", role: .destructive) {
                                do { for entry in contents.entries { try store.delete(entry.id) } }
                                catch { storageError = true }
                                reload()
                            }
                        }
                } header: { Text("History") } footer: {
                    Text("Transcripts stay on this iPhone. Shortening retention deletes older entries. Clearing history leaves keyboard results and failed recordings alone.")
                }
                Section {
                    Toggle("Keep failed recordings", isOn: Binding(get: { preferences.keepFailures }, set: { enabled in
                        var updated = preferences
                        updated.keepFailures = enabled
                        configure(updated)
                    }))
                } header: { Text("Recovery") } footer: {
                    Text("Save new failed Mac recordings on this iPhone for up to 24 hours. Foil removes them after a successful retry or when you discard them.")
                }
            }.navigationTitle("Settings")
        }
    }

    private func configure(_ updated: DictationHistory.Preferences) {
        do { try store.configure(updated); preferences = updated; reload() }
        catch { storageError = true }
    }

    private func reload() {
        loading?.cancel()
        loading = Task { [store] in
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try (store.preferences(), store.load())
                }.value
                guard !Task.isCancelled else { return }
                preferences = result.0
                contents = result.1
                if case .recovery(let clip) = sheet, !contents.clips.contains(clip), !provider.retrying {
                    sheet = nil
                }
                if case .transcript(let entry, _) = sheet, !contents.entries.contains(entry) {
                    sheet = nil
                }
            } catch { if !Task.isCancelled { storageError = true } }
        }
    }

    private func copy(_ entry: DictationHistory.Entry) {
        UIPasteboard.general.string = entry.text
        if snapshot.dictationID == entry.id { dismissed = entry.id.uuidString }
        withAnimation { copied = entry.id }
    }
}
