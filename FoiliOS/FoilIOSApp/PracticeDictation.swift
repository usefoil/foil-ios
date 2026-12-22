import Foundation

/// Held in memory only while practicing. The keyboard consumes before inserting,
/// so both its receipt and the host field are required.
struct PracticeDictation {
    let request: UUID
    let expected: String

    init?(request: UUID, snapshot: FoilKeyboardSnapshot) {
        guard snapshot.dictationID == request, let text = snapshot.insertableTranscript() else { return nil }
        self.request = request
        expected = text
    }

    func matches(field: String, receipt: FoilKeyboardStorageReport) -> Bool {
        receipt.operation == "insert" && receipt.consumedDictationID == request
            && receipt.consumedHadInsertableTranscript == true && receipt.insertedCharacterCount == expected.count
            && field == expected
    }

    static func checkedKeyboard(_ health: FoilKeyboardHealthReport, since opened: Date) -> Bool {
        health.fullAccessState == .enabled && health.updatedAt >= opened
    }
}

extension PracticeDictation {
    // Direct dictation keeps the transcript in the extension. Confirm an edit,
    // without claiming that speech recognition was accurate.
    static func hasNewInsertion(field: String, receipt: FoilKeyboardStorageReport,
                                since opened: Date, previous: UUID?) -> Bool {
        guard !field.isEmpty, let id = receipt.consumedDictationID, id != previous else { return false }
        return receipt.operation == "insert" && receipt.updatedAt > opened &&
            receipt.consumedPhase == .complete && receipt.consumedHadInsertableTranscript == true &&
            receipt.insertedCharacterCount == field.count && receipt.canonicalWriteSucceeded &&
            receipt.canonicalVerificationPhase == .idle && receipt.canonicalVerificationHasTranscript == false
    }
}

enum MacSetupStage {
    case pair, reconnect, permission, keyboard, dictate

    static func resolve(paired: Bool, connected: Bool, microphone: FoilMicrophoneSetupState,
                        direct: Bool, editing: Bool, access: FoilKeyboardFullAccessState) -> Self {
        guard paired else { return .pair }
        // A background health check must not remove a live insertion target.
        guard connected || (editing && direct && microphone == .allowed) else { return .reconnect }
        guard microphone == .allowed && direct else { return .permission }
        return access == .enabled ? .dictate : .keyboard
    }

    var title: String {
        switch self {
        case .pair: String(localized: "Pair your Mac")
        case .reconnect: String(localized: "Connecting to your Mac")
        case .permission: String(localized: "Enable dictation")
        case .keyboard: String(localized: "Add Foil Keyboard")
        case .dictate: String(localized: "Dictate with Foil")
        }
    }
}
