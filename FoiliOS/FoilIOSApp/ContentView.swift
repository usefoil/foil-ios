import Combine
import AVFoundation
import SwiftUI

struct ContentView: View {
    let bridge = FoilKeyboardBridge()

    @StateObject var audioCapture = AudioCaptureController()
    @StateObject var transcription = TranscriptionController()
    @State var snapshot = FoilKeyboardSnapshot.initial
    @State private var storageReport = FoilKeyboardStorageReport.initial
    @State var keyboardHealth = FoilKeyboardHealthReport.initial
    @State var secureEntry = ""
    @State var providerKeyEntry = ""
    @State var providerCredentialMessage = ""
    @State var showDiagnostics = false
    @State private var lastHandledCommandID: String?
    @AppStorage("foil.onboarding.selectedRoute.v1") var selectedRouteID = FoilDictationLoopPresenter.defaultBetaRouteID
    private let refreshTimer = Timer.publish(every: 0.75, on: .main, in: .common).autoconnect()

    @Environment(\.scenePhase) private var scenePhase
    @State var microphone = FoilContentPresentationSupport.microphoneSetupState
    @State var session = KeyboardMicSession()
    @State var showingTools = false
    @State private var externalStart = false
    @State var pendingGroqClip: URL?
    @State var showingSession = false
    @AppStorage("foil.keyboard.preferSessions") var preferSessions = false

    private var showsMacHome: Bool {
        guard selectedRouteID == FoilDictationLoopPresenter.macRouteID else { return false }
        #if DEBUG
        return session.status == nil && !session.starting && (!showingSession || transcription.mac == nil)
        #else
        return true
        #endif
    }

    // Only the visible, idle app runs periodic health checks. An armed keyboard
    // session reconnects on the next user request without any audio replay.
    private var shouldCheckMac: Bool {
        scenePhase == .active && transcription.useMac && transcription.mac != nil &&
            SessionShortcut.shared.pending == nil && !showingTools && !session.starting && session.status == nil &&
            transcription.status != "Transcribing" && !audioCapture.isRecording
    }

    private var showingHandoff: Bool {
        externalStart && (session.starting || session.status != nil || SessionShortcut.shared.pending?.keyboard != nil)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    if showingHandoff {
                        KeyboardHandoffView(session: session)
                            .frame(minHeight: geometry.size.height)
                    } else if transcription.macRetryURL != nil {
                        VStack(spacing: 16) {
                            Text("Unsent dictation").font(.title2.bold())
                            Text("Your clip stays on this iPhone until you retry, discard it or close Foil.")
                            if !transcription.retryMatchesMac {
                                Text("This clip can only go to the original paired Mac. Check your destination in Setup & tools.")
                            } else if transcription.verifiedMac != nil {
                                Label("Mac connected. Tap Retry to send this clip.", systemImage: "checkmark.circle")
                            } else {
                                Label("Waiting for your Mac on Wi-Fi", systemImage: "wifi")
                            }
                            Button("Retry on Mac") { Task { await transcription.retryMac() } }
                                .buttonStyle(.borderedProminent)
                                .disabled(!transcription.canRetryOnMac)
                            Button("Discard clip", role: .destructive) { transcription.discardRetry() }
                                .disabled(transcription.status == "Transcribing")
                            if transcription.status == "Transcribing" { ProgressView("Transcribing…") }
                        }
                        .multilineTextAlignment(.center).padding().frame(minHeight: geometry.size.height)
                    } else if showsMacHome {
                        MacSetupView(
                            provider: transcription, session: session, microphone: $microphone,
                            health: keyboardHealth, receipt: storageReport,
                            pending: snapshot.insertableTranscript() != nil,
                            busy: audioCapture.isRecording || (session.status == nil && transcription.status == "Transcribing"),
                            preferSessions: $preferSessions
                        )
                    } else {
                        sessionView(height: geometry.size.height)
                    }
                }
            }
            .navigationTitle("Foil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(showingHandoff ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                if showingSession && transcription.useMac && session.status == nil && !session.starting {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back", systemImage: "chevron.left") { showingSession = false }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Setup & tools", systemImage: "slider.horizontal.3") { showingTools = true }
                        .labelStyle(.titleAndIcon)
                        .disabled(session.status != nil || session.starting || transcription.status == "Transcribing")
                }
            }
            .sheet(isPresented: $showingTools, onDismiss: refresh) { tools }
        }
        .onChange(of: selectedRouteID, initial: true) { _, route in
            showingSession = false
            transcription.useMac = route == FoilDictationLoopPresenter.macRouteID
        }
        .task(id: shouldCheckMac) {
            guard shouldCheckMac else { return }
            await transcription.monitorMac()
        }
        .onChange(of: session.status?.session) { previous, current in
            if current == nil { externalStart = false }
            if previous != nil && current == nil && transcription.directEnabled { showingSession = false }
        }
        .onChange(of: transcription.mac) { _, _ in
            showingSession = false
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
            session.end("Audio interrupted. Tap to restart.")
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.mediaServicesWereResetNotification)) { _ in
            session.end("Audio reset. Tap to restart.")
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                refresh()
                acceptKeyboardRequest(url: nil)
            } else if phase == .background {
                SessionShortcut.shared.cancel()
            }
        }
        .task(id: scenePhase == .active ? SessionShortcut.shared.pending?.id : nil) {
            guard scenePhase == .active, let request = SessionShortcut.shared.pending else { return }
            await activateShortcut(request)
        }
        .onAppear(perform: refresh)
        .onReceive(refreshTimer) { _ in
            refresh()
            // Also handle a tap in Foil's own practice field without an app switch.
            if scenePhase == .active { acceptKeyboardRequest(url: nil, external: false) }
            if session.status == nil && !session.starting && transcription.macRetryURL == nil {
                #if DEBUG
                handlePendingCommand()
                #endif
            }
        }
        #if DEBUG || FOIL_LOCAL_HANDOFF
        .onOpenURL { url in
            if url.scheme == FoilIOSConstants.appURLScheme, url.host == "keyboard-session" {
                acceptKeyboardRequest(url: url)
                return
            }
            #if DEBUG
            guard session.status == nil && !session.starting && transcription.macRetryURL == nil else { return }
            showingTools = true
            handleOpenURL(url)
            #endif
        }
        #endif
    }

    private func acceptKeyboardRequest(url: URL?, external: Bool = true) {
        guard let request = KeyboardMicChannel().takeSessionRequest(url: url),
              session.status == nil, !session.starting, transcription.macRetryURL == nil,
              !audioCapture.isRecording, transcription.status != "Transcribing" else { return }
        showingTools = false
        externalStart = external
        SessionShortcut.shared.accept(request)
    }

    private func sessionView(height: CGFloat) -> some View {
        KeyboardMicView(
            session: session,
            microphone: $microphone,
            provider: transcription.useMac || (selectedRouteID == FoilDictationLoopPresenter.iPhoneAPIKeyRouteID && transcription.hasConfiguredAPIKey) ? transcription : nil,
            blocked: audioCapture.isRecording || transcription.status == "Transcribing" || snapshot.insertableTranscript() != nil
        )
        .frame(minHeight: height)
    }

    func refresh() {
        let permission = FoilContentPresentationSupport.microphoneSetupState
        if microphone != permission { microphone = permission }
        snapshot = bridge.load()
        storageReport = bridge.storageReport()
        keyboardHealth = bridge.keyboardHealthReport()
    }

    private func handlePendingCommand() {
        FoilContentCommandRouter.handlePendingCommand(
            bridge: bridge,
            lastHandledCommandID: &lastHandledCommandID,
            audioCapture: audioCapture,
            transcription: transcription,
            refresh: refresh
        )
    }

    func retryRecordingFromTranscriptReview() {
        bridge.reset()
        refresh()
        Task { await audioCapture.startRecording() }
    }

    var storageReportSummary: String {
        FoilContentPresentationSupport.storageReportSummary(storageReport)
    }

    var recoveryMessage: String? {
        FoilContentPresentationSupport.recoveryMessage(
            keyboardFullAccessState: keyboardHealth.fullAccessState,
            keyboardHealthPresentation: keyboardHealthPresentation,
            snapshot: snapshot,
            audioRecoveryMessage: audioCapture.recoveryMessage,
            transcriptionRecoveryMessage: transcription.recoveryMessage,
            storageHealthPresentation: storageHealthPresentation
        )
    }

    var handoffGuidance: String? {
        FoilContentPresentationSupport.handoffGuidance(for: snapshot.phase)
    }

    var canRetryTranscription: Bool {
        transcription.recoveryMessage != nil &&
            !transcription.providerRecoveryRequiresKeyUpdate &&
            audioCapture.lastRecordingURL != nil &&
            !audioCapture.isRecording
    }

    var keyboardHealthSummary: String {
        keyboardHealthPresentation.detail
    }

    var keyboardHealthPresentation: FoilKeyboardHealthPresentation {
        FoilDictationLoopPresenter.keyboardHealthPresentation(report: keyboardHealth)
    }

    private var storageHealthPresentation: FoilStorageHealthPresentation {
        FoilDictationLoopPresenter.storageHealthPresentation(
            snapshot: snapshot,
            storageReport: storageReport
        )
    }

    var setupReadiness: FoilSetupReadinessPresentation {
        FoilDictationLoopPresenter.setupReadinessPresentation(
            hasProviderKey: transcription.hasConfiguredAPIKey,
            microphoneState: microphone,
            keyboardHealth: keyboardHealth,
            snapshot: snapshot
        )
    }

    var storageHealthSummary: String {
        storageHealthPresentation.detail
    }

    var onboardingReadiness: FoilOnboardingReadinessPresentation {
        FoilDictationLoopPresenter.onboardingReadinessPresentation(
            selectedRouteID: selectedRouteID,
            hasConfiguredAPIKey: transcription.hasConfiguredAPIKey,
            microphoneAllowed: microphone == .allowed,
            keyboardHealth: keyboardHealth,
            storageReport: storageReport,
            snapshot: snapshot
        )
    }

    var dictationStage: FoilAppLoopPresentation {
        FoilDictationLoopPresenter.appPresentation(
            snapshot: snapshot,
            isRecording: audioCapture.isRecording,
            hasSavedRecording: audioCapture.lastRecordingURL != nil,
            isTranscribing: transcription.status == "Transcribing",
            recoveryMessage: recoveryMessage,
            providerRecoveryRequiresKeyUpdate: transcription.providerRecoveryRequiresKeyUpdate
        )
    }

    var shouldPrioritizeSetup: Bool {
        FoilDictationLoopPresenter.shouldPrioritizeSetup(
            onboardingReadiness: onboardingReadiness,
            snapshot: snapshot,
            isRecording: audioCapture.isRecording,
            hasSavedRecording: audioCapture.lastRecordingURL != nil,
            isTranscribing: transcription.status == "Transcribing"
        )
    }

    var transcriptReviewPresentation: FoilTranscriptReviewPresentation? {
        FoilDictationLoopPresenter.transcriptReviewPresentation(
            snapshot: snapshot,
            hasSavedRecording: audioCapture.lastRecordingURL != nil
        )
    }

    private func handleOpenURL(_ url: URL) {
        FoilContentCommandRouter.handleOpenURL(
            url,
            bridge: bridge,
            audioCapture: audioCapture,
            transcription: transcription,
            refresh: refresh
        )
    }

    func performPrimary(_ action: FoilAppPrimaryAction) {
        FoilContentCommandRouter.perform(
            action,
            bridge: bridge,
            audioCapture: audioCapture,
            requestTranscription: requestGroqTranscription,
            refresh: refresh
        )
    }

    func performSecondary(_ action: FoilAppSecondaryAction) {
        FoilContentCommandRouter.perform(action, audioCapture: audioCapture, refresh: refresh)
    }
}
