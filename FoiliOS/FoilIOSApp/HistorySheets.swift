import SwiftUI

struct TranscriptSheet: View {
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
                Text(entry.text).font(.title3).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .safeAreaInset(edge: .bottom) {
                VStack {
                    Button { copy(); dismiss() } label: {
                        Label("Copy text", systemImage: "doc.on.doc").frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent)
                    if pending {
                        Button("Keep in History") { keep(); dismiss() }
                    } else {
                        Button("Delete dictation", role: .destructive) { confirming = true }
                            .confirmationDialog("Delete this transcript?", isPresented: $confirming, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    do { try delete(); dismiss() } catch { failed = true }
                                }
                            }
                    }
                }.controlSize(.large).padding()
            }
            .alert("Couldn’t delete transcript", isPresented: $failed) { Button("OK") {} }
            .navigationTitle(entry.date.formatted(date: .abbreviated, time: .shortened))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct RecoverySheet: View {
    @ObservedObject var provider: TranscriptionController
    let clip: DictationHistory.Clip
    let refresh: () -> Void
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
                    Text(clip.date.formatted(date: .abbreviated, time: .shortened)).font(.headline)
                    if !approved {
                        Text("Only the original Mac pairing can receive this recording.")
                    } else if !connected {
                        Text("Open Foil on your Mac and connect both devices to the same Wi-Fi network.")
                    }
                    Text("Saved on this iPhone until \(clip.expires.formatted(date: .abbreviated, time: .shortened)).")
                        .foregroundStyle(.secondary)
                    if let problem { Text(problem).foregroundStyle(.red) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .safeAreaInset(edge: .bottom) {
                VStack {
                    if working {
                        ProgressView(provider.retrying ? "Transcribing…" : "Connecting…")
                    } else if approved {
                        Button { Task { await recover() } } label: {
                            Text(connected ? "Retry transcription" : "Reconnect").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).disabled(provider.checkingMac)
                    }
                    Button("Discard recording", role: .destructive) { confirming = true }
                        .disabled(working)
                        .confirmationDialog("Discard this recording?", isPresented: $confirming, titleVisibility: .visible) {
                            Button("Discard", role: .destructive) {
                                do { try provider.history.discard(clip); refresh(); dismiss() }
                                catch { problem = "Couldn’t discard this recording." }
                            }
                        }
                }.controlSize(.large).padding()
            }
            .navigationTitle("Recover dictation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.disabled(working) }
        }
        .interactiveDismissDisabled(working)
    }

    private func recover() async {
        guard !working else { return }
        working = true
        defer { working = false }
        problem = nil
        do {
            if connected {
                try await provider.retryMac(clip)
                refresh()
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
