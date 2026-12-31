import Foundation

public enum Beep {
    public static let duration = 0.3

    /// A sine tone with short ramps, so its edges don't click (a click would look like a shot).
    public static func samples(frequency: Double, volume: Double, sampleRate: Double) -> [Float] {
        let count = Int(duration * sampleRate)
        let ramp = 0.005 * sampleRate
        return (0..<count).map { i in
            let edge = min(Double(i), Double(count - 1 - i))
            let envelope = min(1, edge / ramp)
            return Float(volume * envelope * sin(2 * .pi * frequency * Double(i) / sampleRate))
        }
    }

    /// When the microphone can hear a beep that started at `start`, with margin for latency error and room echo.
    public static func window(startingAt start: Double) -> ClosedRange<Double> {
        (start - 0.05)...(start + duration + 0.15)
    }
}

/// Converts microphone capture times to seconds since the shooter heard the beep.
public struct StringClock: Equatable, Sendable {
    private let audibleBeep: Double
    private let inputLatency: Double

    /// Times are host-clock seconds; latencies are what the audio session reports.
    public init(beepScheduledAt: Double, outputLatency: Double, inputLatency: Double) {
        audibleBeep = beepScheduledAt + outputLatency
        self.inputLatency = inputLatency
    }

    public func elapsed(atCapture hostSeconds: Double) -> Double {
        hostSeconds - inputLatency - audibleBeep
    }
}
