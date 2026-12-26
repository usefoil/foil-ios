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

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var appearance
    @Environment(\.scenePhase) private var phase
    @AppStorage("foil.keyboard.preferSessions") private var preferSessions = false
    @AppStorage("foil.dismissedInsertion") private var dismissed = ""
    @State private var page = Page.history
    @State private var sheet: Sheet?
    @State private var contents = DictationHistory.Contents()
    @State private var preferences = DictationHistory.Preferences()
    @State private var query = ""
    @State private var clearing = false
    @State private var deleting = false
    @State private var shortening: Int?
    @State private var loaded = false
    @State private var loading: Task<Void, Never>?
    @State private var storageError = false
    @State private var copied: UUID?
    @State private var recovered: UUID?
    private var accent: Color {
        appearance == .dark ? .mint : Color(red: 0, green: 0.44, blue: 0.4)
    }
    private var store: DictationHistory { provider.history }

    var body: some View {
        tabs
            .tint(accent)
            .sheet(item: $sheet) { selection in
                switch selection {
                case .transcript(let entry, let pending):
                    TranscriptSheet(entry: entry, pending: pending, copy: { copy(entry) },
                        keep: { dismissed = entry.id.uuidString },
                        delete: { try store.delete(entry.id); reload() })
                        .tint(accent)
                        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.medium, .large])
                        .presentationDragIndicator(.visible)
                case .recovery(let clip):
                    RecoverySheet(provider: provider, clips: contents.clips, initial: clip) { id in
                        recovered = id
                        reload()
                    }
                        .tint(accent)
                        .presentationDetents(textSize.isAccessibilitySize || contents.clips.count > 1 ? [.large] : [.medium, .large])
                        .presentationDragIndicator(.visible)
                }
            }
            .task(id: phase) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    if page == .search { HistorySearchContext.shared.setActive(true) }
                    reload()
                    try? await Task.sleep(for: .seconds(60))
                }
            }
            .onChange(of: page == .search && phase == .active, initial: true) { _, active in
                HistorySearchContext.shared.setActive(active)
            }
            .onDisappear {
                HistorySearchContext.shared.setActive(false)
                loading?.cancel()
            }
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

    private var tabs: some View {
        TabView(selection: $page) {
            history.tabItem { Label("History", systemImage: "clock") }.tag(Page.history)
            settings.tabItem { Label("Settings", systemImage: "gearshape") }.tag(Page.settings)
            search.tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(Page.search)
        }
    }

    private var connected: Bool { provider.verifiedMac != nil && provider.useMac }

    private var connectionLabel: String {
        guard provider.useMac else { return "Setup" }
        if provider.mac == nil { return "Set up" }
        if connected { return "Connected" }
        return provider.connectionFailed ? "Offline" : "Checking…"
    }

    private var history: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                transcriptList(contents.entries)
                    .onChange(of: contents.entries.first?.id) { _, id in
                        guard let id, id == recovered else { return }
                        withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(id, anchor: .top) }
                        UIAccessibility.post(notification: .announcement, argument: "Dictation recovered")
                    }
            }
                .navigationTitle("History")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: setup) {
                            HStack {
                                Circle().fill(connected ? Color.green : .orange).frame(width: 8, height: 8)
                                Text(connectionLabel)
                                    .font(.subheadline)
                            }
                        }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    recovery.animation(reduceMotion ? nil : .snappy, value: contents.clips.count)
                }
        }
    }

    private var search: some View {
        NavigationStack {
            transcriptList(contents.entries.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) })
                .navigationTitle("Search")
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                            prompt: "Search history")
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
                                    if recovered == entry.id {
                                        Label("Recovered", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.tint)
                                    }
                                    Text(entry.text).lineLimit(3).foregroundStyle(.primary).privacySensitive()
                                    Text(entry.date, style: .time).font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button { copy(entry) } label: {
                                Image(systemName: copied == entry.id ? "checkmark" : "doc.on.doc")
                                    .contentTransition(.symbolEffect(.replace))
                                    .frame(width: 44, height: 44)
                            }.buttonStyle(.borderless).accessibilityLabel(copied == entry.id ? "Copied" : "Copy text")
                        }.padding(.vertical, 5).id(entry.id)
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if rows.isEmpty {
                if !loaded {
                    ProgressView("Loading history…")
                } else if page == .search && !query.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ContentUnavailableView {
                        Label("No dictations yet", systemImage: "waveform")
                    } description: {
                        Text("Dictate with Foil Keyboard to save transcripts on this iPhone.")
                    } actions: {
                        if provider.mac == nil || !(provider.directEnabled || preferSessions) {
                            Button("Set up keyboard", action: setup).buttonStyle(.borderedProminent)
                        }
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
            let multiple = contents.clips.count > 1
            let title = multiple ? "\(contents.clips.count) recordings saved" : "Recording saved"
            let detail = multiple ? "Choose a recording" : clip.date.formatted(date: .abbreviated, time: .shortened)
            recoveryButton(title, detail: detail, action: "Recover") { sheet = .recovery(clip) }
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
                Image(systemName: action == "Recover" ? "waveform" : "doc.on.doc")
                    .foregroundStyle(.tint).font(.title2)
                VStack(alignment: .leading) {
                    Text(textSize.isAccessibilitySize ? action : title).font(.headline)
                    if !textSize.isAccessibilitySize {
                        Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if textSize.isAccessibilitySize {
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                } else {
                    Text(action).font(.callout.weight(.semibold)).foregroundStyle(.tint)
                }
            }
            .padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.09), radius: 7)
        }.buttonStyle(.plain).padding(.horizontal).padding(.bottom, 6)
            .accessibilityLabel("\(action), \(title), \(detail)")
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    Button("Keyboard setup", systemImage: "keyboard", action: setup)
                    Button("Dictation & privacy", systemImage: "slider.horizontal.3", action: tools)
                }
                Section {
                    Picker("Keep transcripts", selection: Binding(get: { preferences.days }, set: { days in
                        if days > 0 && (preferences.days == 0 || days < preferences.days) {
                            shortening = days
                        } else {
                            setRetention(days)
                        }
                    })) {
                        Text("1 day").tag(1)
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                        Text("Forever").tag(0)
                    }
                    .disabled(!loaded)
                    .alert("Delete older transcripts?",
                        isPresented: Binding(get: { shortening != nil }, set: { if !$0 { shortening = nil } }),
                        presenting: shortening) { days in
                        Button("Keep only the last \(days == 1 ? "day" : "\(days) days")", role: .destructive) {
                            setRetention(days)
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: { _ in
                        Text("Older transcripts will be permanently deleted from this iPhone.")
                    }
                    Button("Clear history", role: .destructive) { clearing = true }
                        .disabled(deleting || (contents.entries.isEmpty && contents.damaged.isEmpty))
                        .alert("Delete all saved transcripts on this iPhone?", isPresented: $clearing) {
                            Button("Cancel", role: .cancel) {}
                            Button("Clear history", role: .destructive) {
                                deleting = true
                                Task { [contents, store] in
                                    defer { deleting = false; reload() }
                                    do { try await Task.detached { try store.clear(contents) }.value }
                                    catch { storageError = true }
                                }
                            }
                        }
                } header: { Text("History") } footer: {
                    Text("History stays on this iPhone. Clearing it leaves keyboard results and saved recordings in place.")
                }
                Section {
                    Toggle("Keep failed recordings", isOn: Binding(get: { preferences.keepFailures }, set: { enabled in
                        var updated = preferences
                        updated.keepFailures = enabled
                        configure(updated)
                    })).disabled(!loaded)
                } header: { Text("Recovery") } footer: {
                    Text("If your Mac can’t transcribe a recording, retry it here within 24 hours. Retrying successfully or discarding deletes the audio.")
                }
            }.navigationTitle("Settings")
        }
    }

    private func setRetention(_ days: Int) {
        var updated = preferences
        updated.days = days
        configure(updated)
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
                loaded = true
                contents = result.1
                if case .recovery = sheet, contents.clips.isEmpty, !provider.retrying {
                    sheet = nil
                }
                if case .transcript(let entry, _) = sheet, !contents.entries.contains(entry) {
                    sheet = nil
                }
            } catch { if !Task.isCancelled { storageError = true } }
        }
    }

    private func copy(_ entry: DictationHistory.Entry) {
        UIPasteboard.general.setItems([["public.utf8-plain-text": entry.text]], options: [.localOnly: true])
        UIAccessibility.post(notification: .announcement, argument: "Copied")
        if snapshot.dictationID == entry.id { dismissed = entry.id.uuidString }
        withAnimation(reduceMotion ? nil : .default) { copied = entry.id }
    }
}
