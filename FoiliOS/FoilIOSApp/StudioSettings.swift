import SwiftUI

struct StudioSettings<History: View>: View {
    @Environment(FoilAppearance.self) private var appearance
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
                                .background(Color(uiColor: FoilTheme.paper))
                                .navigationTitle("My Mac")
                            } label: { macLabel }
                            .disabled(provider.retrying)
                        } else {
                            Button(action: setup) { macLabel }
                        }
                    }
                    Button("Keyboard setup", systemImage: "keyboard", action: setup)
                }
                .listRowBackground(Color(uiColor: FoilTheme.side))
                .listRowSeparatorTint(Color(uiColor: FoilTheme.rule))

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
                .listRowBackground(Color(uiColor: FoilTheme.side))
                .listRowSeparatorTint(Color(uiColor: FoilTheme.rule))

                history()
                    .listRowBackground(Color(uiColor: FoilTheme.side))
                    .listRowSeparatorTint(Color(uiColor: FoilTheme.rule))

                AppSettingsSection(microphone: $microphone, tools: tools)
            }
            .tint(Color(uiColor: FoilTheme.inkColor))
            .scrollContentBackground(.hidden)
            .frame(maxWidth: Studio.isPad ? 700 : .infinity)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: FoilTheme.paper))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(Studio.isPad ? .inline : .automatic)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    StudioBrand(finish: appearance.finish)
                }
            }
        }
    }

    private var macLabel: some View {
        LabeledContent {
            Text(StudioStatus(provider).state)
        } label: {
            Label("My Mac", systemImage: "laptopcomputer")
        }
    }
}

struct AppSettingsSection: View {
    @Environment(FoilAppearance.self) private var appearance
    @Binding var microphone: FoilMicrophoneSetupState
    let tools: () -> Void

    var body: some View {
        Section("App") {
            if FoilTheme.canChoose { ThemePicker() }
            NavigationLink {
                Form { FoilAccessView(microphone: $microphone, showSettings: true) }
                    .foilForm()
                    .navigationTitle("Permissions")
            } label: { Label("Permissions", systemImage: "hand.raised") }
            NavigationLink { DictationTrailView() } label: { Label("Dictation activity", systemImage: "list.bullet") }
            Button("Setup & tools", systemImage: "slider.horizontal.3", action: tools)
            NavigationLink { PrivacyPolicyView() } label: { Label("Privacy policy", systemImage: "lock") }
            NavigationLink {
                Form {
                    StudioBrand(finish: appearance.finish)
                    LabeledContent("Version", value: version("CFBundleShortVersionString"))
                    LabeledContent("Build", value: version("CFBundleVersion"))
                }.foilForm().navigationTitle("About Foil")
            } label: { Label("About Foil", systemImage: "info.circle") }
        }
        .listRowBackground(Color(uiColor: FoilTheme.side))
        .listRowSeparatorTint(Color(uiColor: FoilTheme.rule))
    }

    private func version(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }
}

struct DirectDictationToggle: View {
    @Environment(FoilAppearance.self) private var appearance
    @ObservedObject var provider: TranscriptionController
    let microphone: FoilMicrophoneSetupState
    let changeMode: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { provider.directEnabled }, set: changeMode)) {
            Label("Dictate in place", systemImage: "mic")
        }
        .tint(appearance.switchTint)
        .accessibilityIdentifier("foil-direct-toggle")
        .disabled(provider.retrying || provider.mac == nil || (!provider.directEnabled && microphone != .allowed))
        if let error = provider.directError {
            Text(error).font(.callout).foregroundStyle(.red)
        }
    }
}
