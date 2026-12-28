import SwiftUI

struct StudioSettings<History: View>: View {
    @ObservedObject var provider: TranscriptionController
    @Binding var microphone: FoilMicrophoneSetupState
    let setup: () -> Void
    let tools: () -> Void
    let changeMode: (Bool) -> Void
    @ViewBuilder let history: () -> History

    var body: some View {
        NavigationStack {
            Form {
                Section("Connections") {
                    if provider.useMac {
                        if provider.mac != nil {
                            NavigationLink {
                                ScrollView {
                                    MacPairingView(transcription: provider)
                                        .padding()
                                        .frame(maxWidth: Studio.isPad ? 700 : .infinity)
                                        .frame(maxWidth: .infinity)
                                        .disabled(provider.retrying)
                                }
                                .navigationTitle("My Mac")
                            } label: { macLabel }
                            .disabled(provider.retrying)
                        } else {
                            Button(action: setup) { macLabel }
                        }
                    }
                    Button("Keyboard setup", systemImage: "keyboard", action: setup)
                }
                .listRowBackground(Color(uiColor: Studio.surface))

                Section {
                    if provider.useMac {
                        DirectDictationToggle(provider: provider, microphone: microphone, changeMode: changeMode)
                    }
                    DictationPauseRow()
                } header: {
                    Text("Dictation")
                } footer: {
                    if provider.useMac {
                        if provider.mac == nil {
                            Text("Pair a Mac to enable in-place dictation.")
                        } else if !provider.directEnabled && microphone != .allowed {
                            Text("Allow microphone access in Permissions to dictate in place.")
                        } else {
                            Text("Dictating in place shares your Mac pairing with Foil Keyboard. Turn it off to use five-minute sessions.")
                        }
                    }
                }
                .listRowBackground(Color(uiColor: Studio.surface))

                history().listRowBackground(Color(uiColor: Studio.surface))

                Section("App") {
                    NavigationLink {
                        Form { FoilAccessView(microphone: $microphone, showSettings: true) }
                            .navigationTitle("Permissions")
                    } label: { Label("Permissions", systemImage: "hand.raised") }
                    NavigationLink { DictationTrailView() } label: { Label("Dictation activity", systemImage: "list.bullet") }
                    Button("Setup & tools", systemImage: "slider.horizontal.3", action: tools)
                    NavigationLink { PrivacyPolicyView() } label: { Label("Privacy policy", systemImage: "lock") }
                    NavigationLink {
                        Form {
                            StudioBrand()
                            LabeledContent("Version", value: version("CFBundleShortVersionString"))
                            LabeledContent("Build", value: version("CFBundleVersion"))
                        }.navigationTitle("About Foil")
                    } label: { Label("About Foil", systemImage: "info.circle") }
                }
                .listRowBackground(Color(uiColor: Studio.surface))
            }
            .scrollContentBackground(.hidden)
            .frame(maxWidth: Studio.isPad ? 700 : .infinity)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: Studio.paper))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(Studio.isPad ? .inline : .automatic)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { StudioBrand() } }
        }
    }

    private var macLabel: some View {
        LabeledContent {
            Text(StudioStatus(provider).state)
        } label: {
            Label("My Mac", systemImage: "laptopcomputer")
        }
    }

    private func version(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }
}

struct DirectDictationToggle: View {
    @ObservedObject var provider: TranscriptionController
    let microphone: FoilMicrophoneSetupState
    let changeMode: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { provider.directEnabled }, set: changeMode)) {
            Label("Dictate in place", systemImage: "mic")
        }
        .tint(Color(uiColor: Studio.switchOn))
        .accessibilityIdentifier("foil-direct-toggle")
        .disabled(provider.retrying || provider.mac == nil || (!provider.directEnabled && microphone != .allowed))
        if let error = provider.directError {
            Text(error).font(.callout).foregroundStyle(.red)
        }
    }
}
