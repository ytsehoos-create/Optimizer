import Foundation

/// Finds gunshots (or dry-fire clicks) in a mono audio stream.
///
/// A shot is a sudden onset: the level must cross `threshold` *and* jump well
/// above the recent background, so steady noise doesn't trigger it. After each
/// shot, `deadTime` blocks its echo, then a decaying floor keeps rejecting
/// late, quieter echoes while letting a full-strength follow-up shot through.
///
/// All times are seconds on the caller's clock (the app uses "since the beep").
public struct ShotDetector {
    public struct Config: Equatable, Sendable {
        /// Linear amplitude, 0...1.
        public var threshold: Double
        /// Echo lockout, in seconds.
        public var deadTime: Double
        /// Onsets before this time are ignored.
        public var ignoreBefore: Double
        /// While the timer's own beeps are audible, their tone is notched out.
        public var beepWindows: [ClosedRange<Double>]
        public var beepFrequency: Double

        public init(threshold: Double, deadTime: Double = 0.08, ignoreBefore: Double = 0,
                    beepWindows: [ClosedRange<Double>] = [], beepFrequency: Double = 2900) {
            self.threshold = threshold
            self.deadTime = deadTime
            self.ignoreBefore = ignoreBefore
            self.beepWindows = beepWindows
            self.beepFrequency = beepFrequency
        }
    }

    /// Minimum threshold inside a beep window; a gunshot clears it, what's left of the beep doesn't.
    static let beepWindowThreshold = 0.25
    private static let onsetRatio = 2.5

    public let config: Config
    private let sampleRate: Double
    private var notches: [Notch]
    private var fast = 0.0
    private var slow = 0.0
    private var peak = 0.0
    private var echoFloor = 0.0
    private var lastShot = -Double.infinity
    private let fastCoef, slowCoef, peakDecay, echoDecay: Double

    public init(config: Config, sampleRate: Double) {
        self.config = config
        self.sampleRate = sampleRate
        notches = [1.0, 2, 3]
            .map { $0 * config.beepFrequency }
            .filter { $0 < sampleRate * 0.45 }
            .map { Notch(frequency: $0, sampleRate: sampleRate) }
        fastCoef = 1 - exp(-1 / (0.001 * sampleRate))
        slowCoef = 1 - exp(-1 / (0.030 * sampleRate))
        peakDecay = exp(-1 / (0.001 * sampleRate))
        echoDecay = exp(-1 / (max(config.deadTime, 0.01) * sampleRate))
    }

    /// Processes the next buffer, whose first sample was captured at `startTime`.
    /// Returns the times of any shots in it.
    public mutating func process(_ samples: UnsafeBufferPointer<Float>, startTime: Double) -> [Double] {
        var shots: [Double] = []
        for (i, raw) in samples.enumerated() {
            let time = startTime + Double(i) / sampleRate
            // The filters always run so that their state is settled when a window opens.
            var filtered = Double(raw)
            for n in notches.indices { filtered = notches[n].apply(filtered) }
            let inBeep = config.beepWindows.contains { $0.contains(time) }
            let level = abs(inBeep ? filtered : Double(raw))

            fast += fastCoef * (level - fast)
            slow += slowCoef * (level - slow)
            peak = max(peak * peakDecay, level)
            echoFloor *= echoDecay

            if time - lastShot < config.deadTime {
                echoFloor = max(echoFloor, level)
                continue
            }
            let needed = max(config.threshold, echoFloor, inBeep ? Self.beepWindowThreshold : 0)
            guard peak >= needed, fast > Self.onsetRatio * slow else { continue }
            guard time >= config.ignoreBefore else { continue }
            shots.append(time)
            lastShot = time
            echoFloor = level
        }
        return shots
    }
}

/// Second-order notch filter (RBJ cookbook), wide enough to settle in well under a millisecond.
private struct Notch {
    private let b0, b1, a1, a2: Double
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    init(frequency: Double, sampleRate: Double, q: Double = 2) {
        let w = 2 * Double.pi * frequency / sampleRate
        let alpha = sin(w) / (2 * q)
        let a0 = 1 + alpha
        b0 = 1 / a0
        b1 = -2 * cos(w) / a0
        a1 = b1
        a2 = (1 - alpha) / a0
    }

    mutating func apply(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }
}
