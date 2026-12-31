import Foundation

public enum StartMode: String, Codable, CaseIterable, Sendable { case instant, fixed, random }
public enum ShootingMode: String, Codable, CaseIterable, Sendable { case live, dryFire }
public enum Appearance: String, Codable, CaseIterable, Sendable { case system, light, dark }

public enum BeepTone: String, Codable, CaseIterable, Sendable {
    case low, standard, high
    public var frequency: Double {
        switch self {
        case .low: 1900
        case .standard: 2900
        case .high: 3800
        }
    }
}

public struct TimerSettings: Codable, Equatable, Sendable {
    public static let delayRange = 0.5...10.0
    public static let parRange = 0.5...199.9
    public static let deadTimeRange = 0.03...0.25
    public static let sensitivityRange = 1.0...10.0

    public var startMode = StartMode.random
    public var fixedDelay = 3.0
    public var randomMin = 2.0
    public var randomMax = 5.0

    public var parEnabled = false
    public var parTime = 3.0

    public var mode = ShootingMode.live
    public var liveSensitivity = 5.0
    public var drySensitivity = 5.0
    /// Dry fire only: also use the microphone to time trigger clicks.
    public var detectClicks = false
    public var deadTime = 0.08

    public var tone = BeepTone.standard
    public var volume = 1.0

    /// Stop on its own once a drill's round count has been fired.
    public var stopAtRoundCount = true
    /// Strings per press of Start. Live strings chain only when they stop on their own.
    public var repeatCount = 1
    public var restBetween = 5.0

    public var appearance = Appearance.system

    public init() {}

    public var listens: Bool { mode == .live || detectClicks }
    /// Dry fire without click detection is paced by the par beep, so it always has one.
    public var activePar: Double? { parEnabled || !listens ? parTime : nil }

    public var sensitivity: Double {
        get { mode == .live ? liveSensitivity : drySensitivity }
        set { if mode == .live { liveSensitivity = newValue } else { drySensitivity = newValue } }
    }

    public var threshold: Double { Sensitivity.threshold(for: sensitivity, mode: mode) }

    /// Seconds from pressing Start to the beep.
    public func nextDelay<R: RandomNumberGenerator>(using rng: inout R) -> Double {
        switch startMode {
        case .instant: 0
        case .fixed: fixedDelay
        case .random: Double.random(in: min(randomMin, randomMax)...max(randomMin, randomMax), using: &rng)
        }
    }

    /// Decodes saved settings, using defaults for any key an older version didn't write.
    public static func decode(_ data: Data) -> TimerSettings {
        let defaults = TimerSettings()
        guard let base = try? JSONEncoder().encode(defaults),
              var merged = try? JSONSerialization.jsonObject(with: base) as? [String: Any],
              let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return defaults }
        merged.merge(saved) { $1 }
        guard let json = try? JSONSerialization.data(withJSONObject: merged) else { return defaults }
        return (try? JSONDecoder().decode(TimerSettings.self, from: json)) ?? defaults
    }
}

/// Maps the 1...10 sensitivity scale to a detection threshold. Higher is more sensitive.
public enum Sensitivity {
    private static func decibels(_ mode: ShootingMode) -> (least: Double, most: Double) {
        mode == .live ? (-1, -28) : (-16, -52)
    }

    public static func threshold(for sensitivity: Double, mode: ShootingMode) -> Double {
        let (least, most) = decibels(mode)
        return pow(10, (least + (sensitivity - 1) / 9 * (most - least)) / 20)
    }

    /// The setting that puts the threshold midway (in dB) between background noise and a test shot,
    /// or nil if the shot didn't stand out enough to tell apart.
    public static func calibrated(ambientPeak: Double, shotPeak: Double, mode: ShootingMode) -> Double? {
        let ambient = 20 * log10(max(ambientPeak, 1e-5))
        let shot = 20 * log10(max(shotPeak, 1e-5))
        guard shot - ambient >= 10 else { return nil }
        let (least, most) = decibels(mode)
        let raw = 1 + 9 * ((shot + ambient) / 2 - least) / (most - least)
        let value = (min(max(raw, 1), 10) * 2).rounded() / 2
        let level = 20 * log10(threshold(for: value, mode: mode))
        return level < shot && level > ambient ? value : nil
    }
}
