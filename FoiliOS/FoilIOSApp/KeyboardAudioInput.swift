import AVFoundation
import Accelerate

@MainActor
protocol KeyboardAudioInput: AnyObject {
    var running: Bool { get }
    var pauseDetected: Bool { get }
    var level: UInt8 { get }
    func activate() throws
    func start(pause: DictationPause) throws
    func finish() throws -> URL
    func deactivate()
}

@MainActor
final class LiveKeyboardAudio: KeyboardAudioInput {
    private let engine = AVAudioEngine()
    private let clip = KeyboardClip()
    private var installed = false
    var running: Bool { engine.isRunning }
    var pauseDetected: Bool { clip.pauseDetected }
    var level: UInt8 { clip.level }

    func activate() throws {
        let audio = AVAudioSession.sharedInstance()
        // Keep normal voice processing. Measurement mode left quiet speech below the pause detector.
        try audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
        try audio.setActive(true)
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CocoaError(.fileReadUnknown) }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [clip] buffer, _ in
            clip.append(buffer)
        }
        installed = true
        try engine.start()
    }

    func start(pause: DictationPause) throws { try clip.open(engine.inputNode.outputFormat(forBus: 0), pause: pause) }
    func finish() throws -> URL { try clip.close() }

    func deactivate() {
        engine.stop()
        if installed { engine.inputNode.removeTap(onBus: 0) }
        installed = false
        if let url = try? clip.close() { try? FileManager.default.removeItem(at: url) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

// A level heuristic for short phrases, not speech recognition. Require sustained
// sound before a pause can finish a clip. A single tap or initial silence is insufficient.
struct KeyboardPauseDetector {
    private var normal = Envelope(threshold: 0.004, minimumSound: 0.22)
    // Quiet syllables can fall below the ordinary threshold. Require a longer
    // phrase, a clear peak and a quieter pause before using that evidence.
    private var soft = Envelope(threshold: 0.002, minimumSound: 0.32)
    private var faint = QuietPhrase()
    private var silence = SilenceTimer()
    private let pause: DictationPause

    init(pause: DictationPause = .defaultChoice) { self.pause = pause }

    var detected: Bool {
        pause != .manual && silence.elapsed >= TimeInterval(pause.rawValue) && !silence.pending
    }
    private(set) var level: UInt8 = 0

    mutating func observe(_ buffer: AVAudioPCMBuffer) {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
        let rate = buffer.format.sampleRate
        // iOS can deliver 100 ms taps. Averaging an entire tap hides short
        // syllables. Limit each level estimate to 20 ms and count every frame.
        let window = max(1, Int(rate * 0.02))
        let frames = Int(buffer.frameLength)
        var peak: Float = 0
        for offset in stride(from: 0, to: frames, by: window) {
            let count = min(window, frames - offset)
            var level: Float = 0
            vDSP_rmsqv(samples.advanced(by: offset * buffer.stride), vDSP_Stride(buffer.stride),
                       &level, vDSP_Length(count))
            peak = max(peak, level)
            observe(rms: level, duration: Double(count) / rate)
        }
        level = MicLevel.value(rms: peak)
    }

    mutating func observe(rms: Float, duration: TimeInterval) {
        faint.observe(rms: rms, duration: duration)
        normal.observe(rms: rms, duration: duration, canArm: true)
        soft.observe(rms: rms, duration: duration, canArm: normal.sound >= 0.12)

        // One clock for all three speech detectors. Otherwise a louder detector
        // can expire while another one is hearing a quieter second clause.
        guard normal.armed || soft.armed || faint.armed else { return }
        let threshold: Float = normal.armed ? normal.threshold : (soft.armed ? soft.threshold : 0.0008)
        silence.observe(rms: rms, threshold: threshold, duration: duration)
    }

    private struct SilenceTimer {
        private(set) var elapsed: TimeInterval = 0
        // The first observation has already qualified as sustained speech.
        // Debounce only later onsets, so no part of the first word counts as quiet.
        private static let confirmation: TimeInterval = 0.08
        private var above = Self.confirmation
        private var below: TimeInterval = 0
        private var veryQuiet: TimeInterval = 0
        private var listenForSoftSpeech = false

        // Hold a possible onset across brief gaps between syllables. While
        // undecided, never finish, even if the pause expires mid-syllable.
        var pending: Bool { above > 0 }

        mutating func observe(rms: Float, threshold: Float, duration: TimeInterval) {
            elapsed += duration
            veryQuiet = rms < 0.0012 ? veryQuiet + duration : 0
            if veryQuiet >= 0.3 { listenForSoftSpeech = true }
            let onset = listenForSoftSpeech ? min(threshold, 0.002) : threshold
            if rms >= onset {
                below = 0
                above += duration
                // Confirm 80 ms of sound before restarting the full wait.
                // An isolated click stays part of the original pause.
                if above >= Self.confirmation { elapsed = 0 }
            } else {
                below += duration
                if below >= 0.16 {
                    if above >= Self.confirmation { listenForSoftSpeech = veryQuiet >= 0.3 }
                    above = 0
                }
            }
        }
    }

    // The session input can be much quieter than the keyboard recorder.
    // Require distinct sustained peaks separated by dips. A continuous hum,
    // short taps or bursts separated by silence must not arm this path.
    private struct QuietPhrase {
        var peakDuration: TimeInterval = 0
        var sound: TimeInterval = 0
        var quiet: TimeInterval = 0
        var peaks = 0
        var armed = false

        mutating func observe(rms: Float, duration: TimeInterval) {
            if rms < 0.0008 {
                quiet += duration
                if quiet >= 0.04 { peakDuration = 0 }
                if quiet >= 0.35 && !armed { peaks = 0; sound = 0 }
                return
            }
            quiet = 0
            guard rms >= 0.0011 else { return }
            let previous = peakDuration
            peakDuration += duration
            if previous < 0.04 && peakDuration >= 0.04 { peaks += 1 }
            sound += duration
            if peaks >= 3 && sound >= 0.32 { armed = true }
        }
    }

    private struct Envelope {
        let threshold: Float
        let minimumSound: TimeInterval
        var sound: TimeInterval = 0
        var armed = false
        var quiet: TimeInterval = 0

        mutating func observe(rms: Float, duration: TimeInterval, canArm: Bool) {
            if rms >= threshold {
                sound += duration
                if canArm && sound >= minimumSound { armed = true }
                quiet = 0
            } else {
                quiet += duration
                if quiet >= 0.3 && !armed { sound = 0 }
            }
        }
    }
}

// Synchronize tap callbacks with opening and finalizing the short-lived AAC file.
// With no active request the tap discards each buffer immediately.
final class KeyboardClip: @unchecked Sendable {
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var failed = false
    private var frames: AVAudioFramePosition = 0
    private var detector = KeyboardPauseDetector()
    var pauseDetected: Bool { lock.withLock { detector.detected } }
    var level: UInt8 { lock.withLock { file == nil ? 0 : detector.level } }

    // No retry reference survives an app restart. Only purge our own temporary
    // recordings, once at app launch, before the audio engine can start.
    static func purgeAbandonedClips(in directory: URL = FileManager.default.temporaryDirectory) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "m4a" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasPrefix("foil-mic-"), UUID(uuidString: String(stem.dropFirst("foil-mic-".count))) != nil,
                  (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    func open(_ format: AVAudioFormat, pause: DictationPause = .defaultChoice) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("foil-mic-\(UUID()).m4a")
        let output = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVEncoderBitRateKey: KeyboardMicChannel.audioBitRate,
            AVEncoderBitRateStrategyKey: AVAudioBitRateStrategy_Constant
        ], commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        lock.withLock {
            detector = KeyboardPauseDetector(pause: pause)
            failed = false
            frames = 0
            file = output
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard let file, !failed else { return }
            do {
                detector.observe(buffer)
                try file.write(from: buffer)
                frames += AVAudioFramePosition(buffer.frameLength)
            } catch { failed = true }
        }
    }

    func close() throws -> URL {
        try lock.withLock {
            guard let url = file?.url else { throw CocoaError(.fileNoSuchFile) }
            file = nil
            guard !failed, frames > 0 else {
                try? FileManager.default.removeItem(at: url)
                throw CocoaError(.fileWriteUnknown)
            }
            return url
        }
    }
}
