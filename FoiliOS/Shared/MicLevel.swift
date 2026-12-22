import Foundation

/// Quantized from -60 to -12 dBFS. No samples or level history are persisted.
enum MicLevel {
    static func value(rms: Float) -> UInt8 {
        guard rms.isFinite, rms > 0 else { return 0 }
        return value(decibels: 20 * log10(rms))
    }

    static func value(decibels: Float) -> UInt8 {
        guard decibels.isFinite else { return 0 }
        return UInt8(min(12, max(0, (decibels + 60) / 4)).rounded())
    }

    static func height(_ level: UInt8, index: Int) -> CGFloat {
        let scale: [CGFloat] = [34, 22, 40, 27, 14]
        return 5 + scale[index] * CGFloat(min(12, level)) / 12
    }
}
