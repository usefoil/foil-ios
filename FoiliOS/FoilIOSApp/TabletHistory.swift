import SwiftUI

enum HistoryLayout {
    case phone, compact, column, split

    static func tablet(width: CGFloat, accessibility: Bool) -> Self {
        if width >= 900 && !accessibility { return .split }
        return width < 580 && !accessibility ? .compact : .column
    }

    var showsCard: Bool { self == .phone || self == .column }
}

struct TabletHistory<Rows: View>: View {
    typealias Entry = DictationHistory.Entry
    @Binding var query: String
    let rows: [Entry]
    @Binding var selected: UUID?
    let loadedRecovery: UUID?
    let copied: UUID?
    let status: StudioStatus
    let setup: () -> Void
    let copy: (Entry) -> Void
    let delete: (UUID) throws -> Void
    @ViewBuilder let list: ([Entry], HistoryLayout, UUID?) -> Rows
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var editing: Bool

    var body: some View {
        GeometryReader { bounds in
            let layout = HistoryLayout.tablet(width: bounds.size.width, accessibility: size.isAccessibilitySize)
            let split = layout == .split
            let condensed = split && bounds.size.height < 520
            let current = rows.first { $0.id == selected } ?? rows.first
            HStack(spacing: 0) {
                VStack(spacing: 10) {
                    heading(compact: layout == .compact || condensed)
                        // In a floating window the traffic lights overlay the content.
                        .padding(.top, bounds.safeAreaInsets.top < 35 ? 40 : 16)
                    search
                    ScrollViewReader { proxy in
                        list(rows, layout, split ? current?.id : nil)
                            .scrollDismissesKeyboard(.interactively)
                            .onChange(of: layout) { _, _ in
                                // The connection card moves between panes and row heights change.
                                guard let selected, selected == current?.id else { return }
                                proxy.scrollTo(selected, anchor: .center)
                            }
                            .onChange(of: loadedRecovery) { _, id in
                                guard let id, rows.contains(where: { $0.id == id }) else { return }
                                selected = id
                                withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(id, anchor: .top) }
                                UIAccessibility.post(notification: .announcement, argument: "Dictation recovered")
                            }
                    }
                }
                .frame(maxWidth: split ? min(bounds.size.width * 0.36, 460) : 700)
                if split {
                    Divider()
                    VStack(spacing: 20) {
                        if !condensed { StudioConnection(status: status, action: setup) }
                        if let entry = current {
                            TranscriptReader(entry: entry, condensed: condensed, copied: copied == entry.id,
                                             copy: { copy(entry) }, delete: { try delete(entry.id) })
                                .id(entry.id)
                        } else {
                            Spacer()
                        }
                    }
                    .frame(maxWidth: 850)
                    .padding(condensed ? 12 : 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: Studio.paper))
        }
    }

    private func heading(compact: Bool) -> some View {
        HStack {
            Text("History").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            if compact {
                Button(action: setup) {
                    Label(status.compactTitle, systemImage: "laptopcomputer")
                        .font(.subheadline.weight(.semibold)).lineLimit(1)
                        .padding(10).background(Color(uiColor: Studio.mist), in: Capsule())
                }
                .accessibilityIdentifier("studio.connection")
                .accessibilityLabel("\(status.state), \(status.title), \(status.detail)")
            } else if !size.isAccessibilitySize {
                StudioBrand()
            }
        }.padding(.horizontal, 22)
    }

    private var search: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search history", text: $query)
                    .focused($editing)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .submitLabel(.search).onSubmit { editing = false }
                if !query.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly).frame(minWidth: 36, minHeight: 44)
                }
            }
            .padding(.horizontal, 12).frame(minHeight: 46)
            .background(Color(uiColor: Studio.surface), in: .rect(cornerRadius: 14))
            if editing {
                Button("Done") { editing = false }
                    .frame(minHeight: 44).accessibilityIdentifier("history-search-done")
            }
        }.padding(.horizontal, 20)
    }
}

private struct TranscriptReader: View {
    let entry: DictationHistory.Entry
    let condensed: Bool
    let copied: Bool
    let copy: () -> Void
    let delete: () throws -> Void
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: condensed ? 8 : 16) {
            HStack {
                Label("Transcript", systemImage: "text.alignleft").font(.headline)
                Spacer()
                Button(action: copy) {
                    Label(copied ? "Copied" : "Copy text", systemImage: copied ? "checkmark" : "doc.on.doc")
                }.studioProminent().controlSize(.large)
                if condensed { actions }
            }
            let words = entry.text.split(whereSeparator: \.isWhitespace).count
            Text("\(entry.date.formatted(date: .abbreviated, time: .shortened)) · ^[\(words) word](inflect: true)")
                .font(.subheadline).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                Text(entry.text).font(.title3).lineSpacing(5)
                    .textSelection(.enabled).privacySensitive()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("history-reader")
            }
            if !condensed {
                Divider()
                HStack {
                    Label("Saved on this iPad", systemImage: "lock").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    actions
                }
            }
        }
        .padding(condensed ? 14 : 24)
        .background(Color(uiColor: Studio.surface), in: .rect(cornerRadius: 22))
        .alert("Delete this transcript?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                do { try delete() } catch { failed = true }
            }
        }
        .alert("Couldn’t delete transcript", isPresented: $failed) { Button("OK") {} }
    }

    private var actions: some View {
        Menu {
            Button("Delete dictation", systemImage: "trash", role: .destructive) { confirming = true }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44)
        }.accessibilityLabel("Transcript actions")
    }
}
