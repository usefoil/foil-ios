import SwiftUI

extension ContentView {
    func saveProviderKey() {
        do {
            try transcription.saveGroqAPIKey(providerKeyEntry)
            providerKeyEntry = ""
            providerCredentialMessage = "Groq key saved. Provider will verify on the next transcription."
        } catch {
            providerCredentialMessage = error.localizedDescription
        }
    }

    func clearProviderKey() {
        do {
            try transcription.clearGroqAPIKey()
            providerKeyEntry = ""
            providerCredentialMessage = "Groq key cleared"
        } catch {
            providerCredentialMessage = error.localizedDescription
        }
    }

    func requestGroqTranscription() {
        guard !transcription.useMac, !audioCapture.isRecording else { return }
        pendingGroqClip = audioCapture.lastRecordingURL
    }

    var tools: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    DictationPausePicker()
                    if transcription.useMac, transcription.macRetryURL == nil {
                        if transcription.mac != nil {
                            MacPairingView(transcription: transcription)
                                .padding(14)
                                .background(.thinMaterial, in: .rect(cornerRadius: 12))
                            Toggle(isOn: Binding(
                                get: { transcription.directEnabled },
                                set: { enabled in
                                    transcription.setDirectEnabled(enabled)
                                    if transcription.directEnabled == enabled {
                                        preferSessions = !enabled
                                        showingSession = false
                                    }
                                }
                            )) {
                                Text("Dictate in place")
                                Text("Share your Mac pairing with Foil Keyboard. Turn off to use five-minute sessions.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            .accessibilityIdentifier("foil-direct-toggle")
                            .disabled(!transcription.directEnabled && microphone != .allowed)
                            #if DEBUG
                            Button("Use a five-minute session", systemImage: "timer") {
                                showingSession = true
                                showingTools = false
                            }
                            .accessibilityIdentifier("foil-session-option")
                            #endif
                            if let error = transcription.directError {
                                Text(error).font(.callout).foregroundStyle(.red)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Permissions").font(.headline)
                        FoilAccessView(microphone: $microphone, showSettings: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(.thinMaterial, in: .rect(cornerRadius: 12))

                    NavigationLink("Dictation activity") { DictationTrailView() }
                        .accessibilityIdentifier("foil-activity")
                    NavigationLink("Privacy policy", value: ToolsPage.privacy)
                        .accessibilityIdentifier("foil-privacy-policy")
                    primaryFlowSections

                    if !transcription.useMac, let handoffGuidance {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Handoff")
                                .font(.headline)
                            FoilStatusRow(handoffGuidance, systemImage: "arrow.left.arrow.right")
                                .font(.callout)
                        }
                    }

                    if !transcription.useMac, let recoveryMessage {
                        FoilRecoverySection(
                            message: recoveryMessage,
                            showsProviderKeyRecovery: transcription.providerRecoveryRequiresKeyUpdate,
                            keyboardRecoverySteps: keyboardHealthPresentation.recoverySteps,
                            canRetryTranscription: canRetryTranscription,
                            retryTranscription: {
                                requestGroqTranscription()
                            },
                            resetSharedState: {
                                bridge.reset()
                                refresh()
                            },
                            providerCredentialEditor: {
                                providerCredentialEditor
                            }
                        )
                    }

                    #if DEBUG
                    FoilAdvancedSupportDisclosure(
                        isExpanded: $showDiagnostics,
                        secureEntry: $secureEntry,
                        storageReportSummary: storageReportSummary,
                        transcriptReviewVisible: transcriptReviewPresentation != nil,
                        lastRecordingName: audioCapture.lastRecordingURL?.lastPathComponent,
                        markListening: {
                            bridge.markListening()
                            refresh()
                        },
                        completeFakeTranscript: {
                            bridge.completeFakeTranscript()
                            refresh()
                        },
                        resetSharedState: {
                            bridge.reset()
                            refresh()
                        }
                    )

                    #endif
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .navigationDestination(for: ToolsPage.self) { _ in PrivacyPolicyView() }
            .confirmationDialog("Send recording to Groq?", isPresented: Binding(
                get: { pendingGroqClip != nil },
                set: { if !$0 { pendingGroqClip = nil } }
            ), titleVisibility: .visible, presenting: pendingGroqClip) { clip in
                Button("Send to Groq") {
                    Task {
                        guard clip == audioCapture.lastRecordingURL, !audioCapture.isRecording,
                              !transcription.useMac else { return }
                        await transcription.transcribeLatestRecording(clip)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Groq will receive this audio and your API key for transcription. Groq’s data controls apply.")
            }
            .onDisappear { pendingGroqClip = nil }
            .navigationTitle("Setup & tools")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: refresh)
            .toolbar { Button("Done") { showingTools = false } }
        }
    }

    @ViewBuilder
    private var primaryFlowSections: some View {
        if transcription.useMac {
            if let transcriptReviewPresentation { transcriptReviewPanel(transcriptReviewPresentation) }
            DisclosureGroup("Transcription options") { routeFirstOnboardingPanel }
        } else if shouldPrioritizeSetup {
            routeFirstOnboardingPanel
            dictationConsole
            if let transcriptReviewPresentation {
                transcriptReviewPanel(transcriptReviewPresentation)
            }
        } else {
            dictationConsole
            if let transcriptReviewPresentation {
                transcriptReviewPanel(transcriptReviewPresentation)
            }
            routeFirstOnboardingPanel
        }
    }

    private var dictationConsole: some View {
        FoilDictationConsoleView(
            stage: dictationStage,
            snapshotMessage: snapshot.message,
            audioStatus: audioCapture.status,
            transcriptionStatus: transcription.status,
            isRecording: audioCapture.isRecording,
            level: audioCapture.level,
            hasSavedRecording: audioCapture.lastRecordingURL != nil,
            performPrimary: performPrimary,
            performSecondary: performSecondary,
            startRecording: {
                Task { await audioCapture.startRecording() }
            },
            stopRecording: {
                audioCapture.stopRecording()
                refresh()
            },
            cancelRecording: {
                audioCapture.cancelRecording()
                refresh()
            },
            transcribeLatest: {
                requestGroqTranscription()
            }
        )
    }

    private func transcriptReviewPanel(_ presentation: FoilTranscriptReviewPresentation) -> some View {
        FoilTranscriptReviewPanel(
            presentation: presentation,
            canRetry: presentation.canRetryRecording && !audioCapture.isRecording,
            retry: retryRecordingFromTranscriptReview,
            reset: {
                bridge.reset()
                refresh()
            }
        )
    }

    private var providerCredentialEditor: some View {
        FoilProviderCredentialEditor(
            providerKeyEntry: $providerKeyEntry,
            message: providerCredentialMessage,
            hasConfiguredAPIKey: transcription.hasConfiguredAPIKey,
            save: saveProviderKey,
            clear: clearProviderKey
        )
    }

    private var routeFirstOnboardingPanel: some View {
        FoilRouteFirstOnboardingPanel(
            transcription: transcription,
            selectedRouteID: $selectedRouteID,
            setupReadiness: setupReadiness,
            onboardingReadiness: onboardingReadiness,
            providerCredentialSummary: transcription.credentialSummary,
            hasConfiguredAPIKey: transcription.hasConfiguredAPIKey,
            keyboardFullAccessEnabled: keyboardHealth.fullAccessState == .enabled,
            keyboardHealthSummary: keyboardHealthSummary,
            storageHealthSummary: storageHealthSummary,
            resetSharedState: {
                bridge.reset()
                refresh()
            },
            providerCredentialEditor: {
                providerCredentialEditor
            }
        )
    }
}

private enum ToolsPage: Hashable { case privacy }
