import SwiftUI

struct TranscriptSheet: View {
    @Environment(\.foilFinish) private var finish
    let entry: DictationHistory.Entry
    let pending: Bool
    let copy: () -> Void
    let keep: () -> Void
    let delete: () throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(entry.text).font(.title3).textSelection(.enabled).privacySensitive()
                    .frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .background(finish.canvas)
            .safeAreaInset(edge: .bottom) {
                VStack {
                    Button { copy(); dismiss() } label: {
                        Label("Copy text", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }.studioProminent()
                    if pending {
                        Button("Keep in History") { keep(); dismiss() }
                    } else {
                        Button("Delete dictation", role: .destructive) { confirming = true }
                            .alert("Delete this transcript?", isPresented: $confirming) {
                                Button("Cancel", role: .cancel) {}
                                Button("Delete", role: .destructive) {
                                    do { try delete(); dismiss() } catch { failed = true }
                                }
                            }
                    }
                }.controlSize(.large).frame(maxWidth: .infinity).padding()
                    .background(.regularMaterial)
            }
            .alert("Couldn’t delete transcript", isPresented: $failed) { Button("OK") {} }
            .navigationTitle(entry.date.formatted(date: .abbreviated, time: .shortened))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct RecoverySheet: View {
    @Environment(\.foilFinish) private var finish
    @ObservedObject var provider: TranscriptionController
    let clips: [DictationHistory.Clip]
    let initial: DictationHistory.Clip
    // A refresh must never redirect a pending action to a different recording.
    @State private var selected: DictationHistory.Clip?
    private var clip: DictationHistory.Clip { selected ?? initial }
    let refresh: (UUID?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var working = false
    @State private var problem: String?

    private var approved: Bool { provider.useMac && clip.matches(provider.mac) }
    private var connected: Bool { approved && provider.verifiedMac != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if clips.count > 1 {
                        Text("Choose a recording").font(.headline)
                        ForEach(clips) { item in
                            Button {
                                selected = item
                                problem = nil
                            } label: {
                                HStack {
                                    Text(item.date.formatted(date: .abbreviated, time: .standard))
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName: item.id == clip.id ? "checkmark.circle.fill" : "circle")
                                }.frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .disabled(working)
                            .accessibilityAddTraits(item.id == clip.id ? .isSelected : [])
                            Divider()
                        }
                    } else {
                        Text(clip.date.formatted(date: .abbreviated, time: .shortened)).font(.headline)
                    }
                    if !approved {
                        Text("This recording needs its original Mac pairing. You can keep it here or discard it.")
                    } else if !connected {
                        Text("Open Foil on your Mac and connect both devices to the same Wi-Fi network.")
                    }
                    Text("Available until \(clip.expires.formatted(date: .abbreviated, time: .shortened)).")
                        .foregroundStyle(.secondary)
                    if let problem { Text(problem).foregroundStyle(.red) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .background(finish.canvas)
            .safeAreaInset(edge: .bottom) {
                VStack {
                    if working {
                        ProgressView(provider.retrying ? "Transcribing…" : "Connecting…")
                    } else if approved {
                        Button { [clip] in Task { await recover(clip) } } label: {
                            Text(connected ? "Retry transcription" : "Reconnect").frame(maxWidth: .infinity)
                        }.studioProminent().disabled(provider.checkingMac)
                    }
                    Button("Discard recording", role: .destructive) { confirming = true }
                        .disabled(working)
                        .alert("Discard this recording?", isPresented: $confirming) {
                            Button("Cancel", role: .cancel) {}
                            Button("Discard", role: .destructive) {
                                do { try provider.history.discard(clip); refresh(nil); dismiss() }
                                catch { problem = "Couldn’t discard this recording." }
                            }
                        }
                }.controlSize(.large).frame(maxWidth: .infinity).padding()
                    .background(.regularMaterial)
            }
            .navigationTitle("Recover dictation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.disabled(working) }
        }
        .interactiveDismissDisabled(working)
        .onChange(of: clips) { _, items in
            if !items.contains(clip) && !working { dismiss() }
        }
    }

    private func recover(_ selected: DictationHistory.Clip) async {
        guard !working, selected == clip, clips.contains(selected) else { return }
        working = true
        defer {
            working = false
            if clip.expires <= Date() { dismiss() }
        }
        problem = nil
        do {
            if connected {
                try await provider.retryMac(selected)
                refresh(selected.id)
                dismiss()
            } else {
                try await provider.verifyMac()
            }
        } catch WiFiWireError.noSpeech {
            problem = "No speech detected. You can discard this recording."
        } catch {
            problem = "Couldn’t recover the dictation. Check your Mac and try again."
        }
    }
}
