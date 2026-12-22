import Foundation

extension TranscriptionController {
    static func providerFailurePresentation(for error: Error) -> FoilProviderFailurePresentation {
        if let transcriptionError = error as? TranscriptionError {
            switch transcriptionError {
            case .httpStatus(401), .httpStatus(403):
                return FoilProviderFailurePresentation(
                    status: "Provider key rejected",
                    recoveryMessage: "Replace the saved Groq key below, then tap Transcribe again.",
                    keyboardMessage: "Groq key rejected. Open Foil app to update provider key.",
                    recoveryKind: .updateProviderKey
                )
            case .httpStatus(let status):
                return FoilProviderFailurePresentation(
                    status: "Provider error HTTP \(status)",
                    recoveryMessage: "Wait a moment, then tap Transcribe again. If this repeats, check provider status.",
                    keyboardMessage: "Provider error. Open Foil app to retry.",
                    recoveryKind: .retryable
                )
            case .invalidResponse:
                return FoilProviderFailurePresentation(
                    status: "Provider response unreadable",
                    recoveryMessage: "Tap Transcribe again. If this repeats, reset shared state and record again.",
                    keyboardMessage: "Provider response unreadable. Open Foil app to retry.",
                    recoveryKind: .retryable
                )
            case .missingAPIKey:
                return FoilProviderFailurePresentation(
                    status: TranscriptionError.missingAPIKey.localizedDescription,
                    recoveryMessage: "Save a Groq key below, then tap Transcribe again.",
                    keyboardMessage: "Groq key needed. Open Foil app to add provider key.",
                    recoveryKind: .updateProviderKey
                )
            case .missingRecording:
                return FoilProviderFailurePresentation(
                    status: TranscriptionError.missingRecording.localizedDescription,
                    recoveryMessage: "Record first, then tap Transcribe.",
                    keyboardMessage: "Recording needed. Open Foil app to recover.",
                    recoveryKind: .retryable
                )
            }
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost:
                return FoilProviderFailurePresentation(
                    status: "Network unavailable",
                    recoveryMessage: "Check the connection, then tap Transcribe again.",
                    keyboardMessage: "Network unavailable. Open Foil app to retry.",
                    recoveryKind: .retryable
                )
            default:
                return FoilProviderFailurePresentation(
                    status: "Network request failed",
                    recoveryMessage: "Check the connection or provider status, then tap Transcribe again.",
                    keyboardMessage: "Network request failed. Open Foil app to retry.",
                    recoveryKind: .retryable
                )
            }
        }

        return FoilProviderFailurePresentation(
            status: "Transcription failed",
            recoveryMessage: "Check the key or network, then tap Transcribe again.",
            keyboardMessage: "Transcription failed. Open Foil app to retry.",
            recoveryKind: .retryable
        )
    }
}

enum FoilProviderRecoveryKind: Equatable {
    case retryable
    case updateProviderKey
}

struct FoilProviderFailurePresentation: Equatable {
    var status: String
    var recoveryMessage: String
    var keyboardMessage: String
    var recoveryKind: FoilProviderRecoveryKind
}
