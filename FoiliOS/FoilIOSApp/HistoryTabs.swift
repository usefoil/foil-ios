import SwiftUI

struct HistoryTabs: View {
    @ObservedObject var provider: TranscriptionController
    let snapshot: FoilKeyboardSnapshot
    @Binding var page: Page
    @Binding var microphone: FoilMicrophoneSetupState
    let changeMode: (Bool) -> Void
    let setup: () -> Void
    let tools: () -> Void

    enum Page: String {
        case history, settings, search
        var title: String { rawValue.capitalized }
    }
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
    @Environment(\.scenePhase) private var phase
    @AppStorage("foil.keyboard.preferSessions") private var preferSessions = false
    @AppStorage("foil.dismissedInsertion") private var dismissed = ""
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
    @State private var selected: UUID?
    private var searching: Bool { page == .search || (Studio.isPad && page == .history) }
    private var matches: [DictationHistory.Entry] {
        contents.entries.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
    }
    @Environment(FoilAppearance.self) private var appearance
    private let accent = Color(uiColor: FoilTheme.inkColor)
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
                    if searching { HistorySearchContext.shared.setActive(true) }
                    reload()
                    try? await Task.sleep(for: .seconds(60))
                }
            }
            .onChange(of: searching && phase == .active, initial: true) { _, active in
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
            Group {
                if Studio.isPad {
                    tablet
                } else {
                    history
                }
            }.tabItem { Label("History", systemImage: "clock") }.tag(Page.history)
            settings.tabItem { Label("Settings", systemImage: "gearshape") }.tag(Page.settings)
            if !Studio.isPad {
                search.tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(Page.search)
            }
        }
    }

    private var tablet: some View {
        // A retry finishes before reload publishes its entry. Search results can change independently.
        let loadedRecovery = recovered.flatMap { id in contents.entries.contains { $0.id == id } ? id : nil }
        return TabletHistory(query: $query, rows: matches, selected: $selected, loadedRecovery: loadedRecovery,
                      copied: copied, status: StudioStatus(provider), setup: setup, copy: copy,
                      delete: { id in try store.delete(id); reload() }) { rows, layout, selection in
            transcriptList(rows, layout: layout, selection: selection)
                .safeAreaInset(edge: .bottom) { recovery }
        }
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
                .toolbar { ToolbarItem(placement: .topBarTrailing) { StudioBrand(finish: appearance.finish) } }
                .safeAreaInset(edge: .bottom) {
                    recovery.animation(reduceMotion ? nil : .snappy, value: contents.clips.count)
                }
        }
    }

    private var search: some View {
        NavigationStack {
            transcriptList(matches)
                .navigationTitle("Search")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { StudioBrand(finish: appearance.finish) } }
                .modifier(HistorySearch(query: $query))
        }
    }

    private func transcriptList(_ rows: [DictationHistory.Entry], layout: HistoryLayout = .phone,
                                selection: UUID? = nil) -> some View {
        let groups = Dictionary(grouping: rows) { Calendar.current.startOfDay(for: $0.date) }
        return List {
            if page == .history && layout.showsCard {
                Section {
                    StudioConnection(status: StudioStatus(provider), action: setup)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            if rows.isEmpty {
                emptyHistory
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                Section {
                    ForEach(groups[day] ?? []) { entry in
                        HistoryRow(entry: entry, recovered: recovered == entry.id, copied: copied == entry.id,
                                   selected: selection == entry.id, split: layout == .split, copy: { copy(entry) }) {
                            if Studio.isPad { selected = entry.id }
                            if layout != .split { sheet = .transcript(entry, pending: false) }
                        }.id(entry.id)
                    }
                } header: {
                    Text(dayLabel(day)).font(.headline).foregroundStyle(.primary).textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(18)
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: Studio.paper))
    }

    @ViewBuilder private var emptyHistory: some View {
        if !loaded {
            ProgressView("Loading history…")
        } else if searching && !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            ContentUnavailableView {
                Label {
                    Text("No dictations yet")
                } icon: {
                    Image(uiImage: Studio.mark).resizable().frame(width: 60, height: 47)
                        .foregroundStyle(accent)
                }
            } description: {
                Text("Dictate with Foil Keyboard to save transcripts on this \(Studio.deviceName).")
            } actions: {
                if provider.mac == nil || !(provider.directEnabled || preferSessions) {
                    Button("Set up keyboard", action: setup).studioProminent()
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
        StudioSettings(provider: provider, microphone: $microphone, setup: setup,
                       tools: tools, changeMode: changeMode) {
            Section {
                Picker(selection: Binding(get: { preferences.days }, set: { days in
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
                } label: { Label("Keep transcripts", systemImage: "clock") }
                .disabled(!loaded)
                .alert("Delete older transcripts?",
                    isPresented: Binding(get: { shortening != nil }, set: { if !$0 { shortening = nil } }),
                    presenting: shortening) { days in
                    Button("Keep only the last \(days == 1 ? "day" : "\(days) days")", role: .destructive) {
                        setRetention(days)
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { _ in
                    Text("Older transcripts will be permanently deleted from this \(Studio.deviceName).")
                }
                Toggle("Keep failed recordings", systemImage: "waveform", isOn: Binding(get: { preferences.keepFailures }, set: { enabled in
                    var updated = preferences
                    updated.keepFailures = enabled
                    configure(updated)
                })).tint(appearance.switchTint).disabled(!loaded)
                Button("Clear history", systemImage: "trash", role: .destructive) { clearing = true }
                    .disabled(deleting || (contents.entries.isEmpty && contents.damaged.isEmpty))
                    .alert("Delete all saved transcripts on this \(Studio.deviceName)?", isPresented: $clearing) {
                        Button("Cancel", role: .cancel) {}
                        Button("Clear history", systemImage: "trash", role: .destructive) {
                            deleting = true
                            Task { [contents, store] in
                                defer { deleting = false; reload() }
                                do { try await Task.detached { try store.clear(contents) }.value }
                                catch { storageError = true }
                            }
                        }
                    }
            } header: { Text("History & privacy") } footer: {
                Text("History stays on this \(Studio.deviceName). Clearing it leaves keyboard results and saved recordings in place. Retry saved recordings within 24 hours. Successful retries and discards delete the audio.")
            }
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
