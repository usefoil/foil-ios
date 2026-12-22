import AVFoundation
import Foundation

@MainActor
final class AudioCaptureController: NSObject, ObservableObject {
    @Published private(set) var status = "Recorder idle"
    @Published private(set) var lastRecordingURL: URL?
    @Published private(set) var recoveryMessage: String?

    @Published private(set) var level: UInt8 = 0
    private var metering: Task<Void, Never>?

    private let bridge = FoilKeyboardBridge()
    private var recorder: AVAudioRecorder?

    var isRecording: Bool {
        recorder?.isRecording == true
    }

    func startRecording() async {
        guard !isRecording else { return }

        guard await requestRecordPermission() else {
            status = "Microphone permission denied"
            recoveryMessage = "Enable Microphone access in Settings, then return to Foil."
            bridge.fail(message: "Microphone blocked. Open Foil app to recover.")
            return
        }

        do {
            recoveryMessage = nil
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [])
            try session.setActive(true)

            let url = makeRecordingURL()
            let recorder = try AVAudioRecorder(url: url, settings: recordingSettings)
            recorder.isMeteringEnabled = true
            recorder.prepareToRecord()
            guard recorder.record() else {
                throw AudioCaptureError.recordingDidNotStart
            }
            if let previous = lastRecordingURL { try? FileManager.default.removeItem(at: previous) }
            self.recorder = recorder
            metering?.cancel()
            metering = Task { [weak self, weak recorder] in
                while let recorder, recorder.isRecording, self != nil, !Task.isCancelled {
                    recorder.updateMeters()
                    self?.level = MicLevel.value(decibels: recorder.averagePower(forChannel: 0))
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
            lastRecordingURL = url
            status = "Recording"
            bridge.markListening()
        } catch {
            recorder = nil
            lastRecordingURL = nil
            status = "Recording failed: \(error.localizedDescription)"
            recoveryMessage = "Try recording again, or reset shared state if the keyboard looks stuck."
            bridge.fail(message: "Recording failed. Open Foil app to retry.")
        }
    }

    func stopRecording() {
        guard let recorder else { return }
        metering?.cancel()
        level = 0
        recorder.stop()
        self.recorder = nil
        status = "Recording saved"
        recoveryMessage = nil
        bridge.save(
            FoilKeyboardSnapshot(
                phase: .processing,
                transcript: nil,
                message: "Recording saved. Tap Transcribe in Foil.",
                updatedAt: Date()
            )
        )
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    func cancelRecording() {
        let recordingURL = recorder?.url ?? lastRecordingURL
        metering?.cancel()
        level = 0
        recorder?.stop()
        recorder = nil
        if let recordingURL {
            try? FileManager.default.removeItem(at: recordingURL)
        }
        lastRecordingURL = nil
        status = "Recording canceled"
        recoveryMessage = nil
        bridge.reset()
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func requestRecordPermission() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }

    private var recordingSettings: [String: Any] {
        [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
    }

    private func makeRecordingURL() -> URL {
        // Keep retries available for the current process without backing up audio.
        FileManager.default.temporaryDirectory.appendingPathComponent("foil-mic-\(UUID()).m4a")
    }
}

private enum AudioCaptureError: LocalizedError {
    case recordingDidNotStart

    var errorDescription: String? {
        switch self {
        case .recordingDidNotStart:
            return "Recorder did not start"
        }
    }
}
