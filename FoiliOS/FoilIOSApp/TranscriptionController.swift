import Foundation

@MainActor
final class TranscriptionController: ObservableObject {
    @Published private(set) var status = "Transcription idle"
    @Published private(set) var recoveryMessage: String?
    @Published private(set) var providerRecoveryKind: FoilProviderRecoveryKind?

    @Published var useMac = false {
        didSet { if !useMac && directEnabled { setDirectEnabled(false) } }
    }
    @Published private(set) var directEnabled = false
    @Published private(set) var directError: String?
    private let keyboardStore: FoilKeychainItem
    @Published private(set) var mac: WiFiPairing?
    let history: DictationHistory
    @Published private(set) var retrying = false
    private(set) var savedFailure: UUID?
    @Published private(set) var lastMacCheck: Date?
    private let macStore: FoilKeychainItem
    private let macJoin: @MainActor (WiFiInvitation, WiFiJoin) async throws -> WiFiPairing
    private let transport: (WiFiPairing) -> any MacDictationTransport
    @Published private(set) var verifiedMac: MacConnection?
    @Published private(set) var checkingMac = false
    @Published private(set) var connectionFailed = false
    private let bridge = FoilKeyboardBridge()
    private let client: any FoilTranscriptionProviding
    private let credentialStore: any FoilCredentialProviding
    private let environment: [String: String]

    init(
        history: DictationHistory = .shared,
        client: any FoilTranscriptionProviding = FoilTranscriptionClient(),
        credentialStore: any FoilCredentialProviding = FoilCredentialStore.shared,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        macStore: FoilKeychainItem = .init(service: "com.neonwatty.FoilIOS.wifi", account: "pairing-v1"),
        keyboardStore: FoilKeychainItem = .keyboardMac,
        macJoin: @escaping @MainActor (WiFiInvitation, WiFiJoin) async throws -> WiFiPairing = {
            try await WiFiPipe.join($0, request: $1)
        },
        macRequest: @escaping @MainActor (Data, WiFiPairing) async throws -> WiFiReply = {
            try await WiFiPipe.request($0, pairing: $1)
        }
    ) {
        self.history = history
        self.macJoin = macJoin
        self.transport = { LocalMacTransport(mac: $0, request: macRequest) }
        self.macStore = macStore
        self.keyboardStore = keyboardStore
        self.client = client
        self.credentialStore = credentialStore
        self.environment = environment
        if let saved = macStore.load() { mac = try? WiFiPairing(code: saved) }
        if let saved = keyboardStore.load() {
            directEnabled = mac?.code == saved
            if !directEnabled { setDirectEnabled(false) }
        }
    }

    func setDirectEnabled(_ enabled: Bool) {
        do {
            if enabled {
                guard useMac, let mac else { return }
                try keyboardStore.save(mac.code)
            } else {
                try keyboardStore.clear()
            }
            directEnabled = enabled
            directError = nil
        } catch {
            directError = "Couldn’t update keyboard access. Unlock your \(Studio.deviceName) and try again."
        }
    }

    var hasConfiguredAPIKey: Bool {
        apiKey != nil
    }

    var credentialSummary: String {
        hasConfiguredAPIKey
            ? "Groq key saved on this \(Studio.deviceName). Provider verifies on the next transcription."
            : "Groq key needed"
    }

    var providerRecoveryRequiresKeyUpdate: Bool {
        providerRecoveryKind == .updateProviderKey
    }

    func saveGroqAPIKey(_ value: String) throws {
        try credentialStore.saveGroqAPIKey(value)
        objectWillChange.send()
    }

    func clearGroqAPIKey() throws {
        try credentialStore.clearGroqAPIKey()
        objectWillChange.send()
    }

    func pairMac(code: String, request: WiFiJoin) async throws {
        let invitation = try WiFiInvitation(code: code)
        let candidate = try await macJoin(invitation, request)
        try Task.checkCancellation()
        let connection = try await transport(candidate).check(identify: false)
        try Task.checkCancellation()
        if mac != candidate, directEnabled {
            try keyboardStore.clear()
            directEnabled = false
        }
        try macStore.save(candidate.code)
        mac = candidate
        verifiedMac = connection
        lastMacCheck = Date()
        connectionFailed = false
    }

    func monitorMac(sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) async {
        while !Task.isCancelled && useMac && mac != nil {
            if !checkingMac { try? await verifyMac() }
            do {
                try await sleep(.seconds(connectionFailed ? 5 : 30))
            } catch { return }
        }
    }

    func verifyMac(identify: Bool = false) async throws {
        if identify && verifiedMac?.activityVersion != 1 { throw WiFiWireError.unavailable }
        guard let mac else { throw WiFiWireError.invalidPairing }
        guard !checkingMac else { throw WiFiWireError.unavailable }
        checkingMac = true
        defer { checkingMac = false }
        do {
            let connection = try await transport(mac).check(identify: identify)
            if identify && connection.activityVersion != 1 { throw WiFiWireError.unavailable }
            try Task.checkCancellation()
            guard self.mac == mac else { throw WiFiWireError.invalidPairing }
            if identify, let request = connection.identificationRequest {
                DictationTrail().record(.identified, request)
            }
            verifiedMac = connection
            lastMacCheck = Date()
            connectionFailed = false
        } catch {
            if self.mac == mac, !Task.isCancelled {
                verifiedMac = nil
                connectionFailed = true
            }
            throw error
        }
    }

    func forgetMac() throws {
        try keyboardStore.clear()
        directEnabled = false
        try macStore.clear()
        mac = nil
        lastMacCheck = nil
        verifiedMac = nil
        connectionFailed = false
    }

    // Recovery is a history operation. Never replace a newer keyboard
    // result or implicitly insert recovered text into the current field.
    func retryMac(_ clip: DictationHistory.Clip) async throws {
        guard !retrying, status != "Transcribing", useMac, let mac, clip.matches(mac) else {
            throw WiFiWireError.invalidPairing
        }
        retrying = true
        defer { retrying = false }
        let data = try history.audio(clip, mac: mac)
        let request = UUID()
        let payload = verifiedMac?.activityVersion == 1 ? try WiFiActivityFrame.tag(data, request: request) : data
        let text = try await transport(mac).transcribe(payload)
        try Task.checkCancellation()
        guard self.mac == mac && useMac else { throw WiFiWireError.invalidPairing }
        guard FoilTranscriptQuality.isAcceptable(text) else { throw WiFiWireError.noSpeech }
        try history.save(text, id: clip.id)
        try history.discard(clip)
    }

    private func transcribeOnMac(_ url: URL, dictationID: UUID?, practice: Bool) async {
        status = "Transcribing"
        recoveryMessage = nil
        providerRecoveryKind = nil
        bridge.save(.init(phase: .processing, message: "Transcribing on your Mac…", updatedAt: Date()))
        savedFailure = nil
        let destination = mac
        let request = dictationID ?? UUID()
        let trail = DictationTrail()
        do {
            guard let mac = destination else { throw WiFiWireError.invalidPairing }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            let payload = verifiedMac?.activityVersion == 1 ? try WiFiActivityFrame.tag(data, request: request) : data
            trail.record(.sending, request)
            let text = try await transport(mac).transcribe(payload)
            try Task.checkCancellation()
            guard FoilTranscriptQuality.isAcceptable(text) else { throw WiFiWireError.noSpeech }
            lastMacCheck = Date()
            trail.record(.received, request)
            status = "Transcribed on Mac"
            if !practice { saveHistory(text, id: request) }
            bridge.complete(transcript: text, message: "Mac transcript ready.", dictationID: request)
        } catch {
            guard !Task.isCancelled else { trail.record(.cancelled, request); return }
            if case WiFiWireError.noSpeech = error {
                trail.record(.noSpeech, request)
                status = "No speech detected"
                recoveryMessage = "Try recording again."
            } else {
                trail.record(.failed, request)
                if !practice, let destination, let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                   (try? history.retain(data, id: request, mac: destination)) == true {
                    savedFailure = request
                }
                verifiedMac = nil
                connectionFailed = true
                status = "Mac unavailable"
                recoveryMessage = savedFailure == nil ? "Check your Mac and record again." : "Retry in Foil History."
            }
            bridge.fail(message: status + ". Return to Foil.")
        }
    }

    private func saveHistory(_ text: String, id: UUID) {
        do { try history.save(text, id: id) }
        catch { recoveryMessage = "Couldn’t save to History. Insert or copy the result now." }
    }

    func cancelKeyboardTranscription() {
        if status == "Transcribing" { status = "Transcription canceled" }
    }

    func transcribeLatestRecording(_ recordingURL: URL?, dictationID: UUID? = nil, practice: Bool = false) async {
        guard let recordingURL else {
            status = TranscriptionError.missingRecording.localizedDescription
            recoveryMessage = "Record first, then tap Transcribe."
            providerRecoveryKind = nil
            return
        }
        if useMac {
            await transcribeOnMac(recordingURL, dictationID: dictationID, practice: practice)
            return
        }
        guard let apiKey else {
            status = TranscriptionError.missingAPIKey.localizedDescription
            recoveryMessage = "Save a Groq key below, then tap Transcribe again."
            providerRecoveryKind = .updateProviderKey
            bridge.fail(message: "Groq key needed. Open Foil app to add provider key.")
            return
        }

        status = "Transcribing"
        recoveryMessage = nil
        providerRecoveryKind = nil
        bridge.save(
            FoilKeyboardSnapshot(
                phase: .processing,
                transcript: nil,
                message: "Transcribing with Groq. Return when the transcript is ready.",
                updatedAt: Date()
            )
        )

        do {
            let transcript = try await client.transcribe(audioFileURL: recordingURL, apiKey: apiKey)
            guard !Task.isCancelled else { return }
            guard FoilTranscriptQuality.isAcceptable(transcript) else {
                status = "No speech detected"
                recoveryMessage = "Record again, or reset shared state to return the keyboard to ready."
                providerRecoveryKind = nil
                bridge.fail(message: "No speech detected. Record again in Foil.")
                return
            }
            let request = dictationID ?? UUID()
            status = "Transcription complete"
            recoveryMessage = nil
            providerRecoveryKind = nil
            if !practice { saveHistory(transcript, id: request) }
            bridge.complete(transcript: transcript, message: "Groq transcript ready. Switch back and tap Insert latest.", dictationID: request)
        } catch {
            guard !Task.isCancelled else { return }
            let presentation = Self.providerFailurePresentation(for: error)
            status = presentation.status
            recoveryMessage = presentation.recoveryMessage
            providerRecoveryKind = presentation.recoveryKind
            bridge.fail(message: presentation.keyboardMessage)
        }
    }

    private var apiKey: String? {
        if let environmentKey = nonEmpty(environment["FOIL_IOS_GROQ_API_KEY"]) {
            return environmentKey
        }
        if let environmentKey = nonEmpty(environment["GROQ_API_KEY"]) {
            return environmentKey
        }
        if let storedKey = credentialStore.loadGroqAPIKey() {
            return storedKey
        }

        #if DEBUG
        return nonEmpty(UserDefaults.standard.string(forKey: "FOIL_IOS_GROQ_API_KEY"))
            ?? nonEmpty(UserDefaults.standard.string(forKey: "GROQ_API_KEY"))
        #else
        return nil
        #endif
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }
}
