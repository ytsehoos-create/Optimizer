import Foundation

public struct Drill: Codable, Identifiable, Hashable, Sendable {
    public enum Scoring: Codable, Hashable, Sendable {
        /// Any miss fails the run.
        case clean
        /// Misses add seconds to the time.
        case timePlus([Penalty])
        /// USPSA minor points divided by time.
        case hitFactor
    }
    public struct Penalty: Codable, Hashable, Sendable {
        public var name: String
        public var seconds: Double
    }
    /// Reached when the final time is under `under` seconds. Listed fastest first.
    public struct Tier: Codable, Hashable, Sendable {
        public var name: String
        public var under: Double
    }

    public var id: String
    public var name: String
    public var summary: String
    public var background = ""
    public var skills: [String] = []
    public var distance: String
    public var target: String
    public var rounds: Int
    public var startPosition: String
    public var setup: [String] = []
    public var steps: [String]
    public var scoringNotes = ""
    public var parTime: Double
    public var scoring: Scoring = .clean
    public var tiers: [Tier] = []

    public init(id: String = UUID().uuidString, name: String, summary: String, distance: String, target: String,
                rounds: Int, startPosition: String, steps: [String], parTime: Double) {
        self.id = id
        self.name = name
        self.summary = summary
        self.distance = distance
        self.target = target
        self.rounds = rounds
        self.startPosition = startPosition
        self.steps = steps
        self.parTime = parTime
    }

    /// Keys for `ShotString.score`, in display order.
    public var scoreFields: [String] {
        switch scoring {
        case .clean: ["Misses"]
        case .timePlus(let penalties): penalties.map(\.name)
        case .hitFactor: ["A", "C", "D", "Miss"]
        }
    }
}

public struct ScoreResult: Equatable, Sendable {
    public var headline: String
    public var detail: String
    public var rating: String?
}

extension Drill {
    /// Scores a run from its time and the hits the shooter entered. Nil until both exist.
    public func result(for string: ShotString) -> ScoreResult? {
        guard let time = string.total, time > 0, let score = string.score else { return nil }
        // A run with missing or extra rounds gets a time but no rating.
        let complete = string.shots.count == rounds
        func rating(_ t: Double) -> String? { complete ? tiers.first { t < $0.under }?.name : nil }
        let countNote = complete ? "" : " · \(string.shots.count) of \(rounds) rounds"

        switch scoring {
        case .clean:
            let misses = score["Misses", default: 0]
            guard misses == 0 else {
                return ScoreResult(headline: "Not clean", detail: "\(misses) outside the scoring zone\(countNote)", rating: nil)
            }
            return ScoreResult(headline: complete ? "Clean \(formatTime(time))" : formatTime(time),
                               detail: "All hits\(countNote)", rating: rating(time))
        case .timePlus(let penalties):
            let added = penalties.reduce(0) { $0 + $1.seconds * Double(score[$1.name, default: 0]) }
            return ScoreResult(headline: formatTime(time + added),
                               detail: "\(formatTime(time)) + \(formatTime(added)) penalty\(countNote)",
                               rating: rating(time + added))
        case .hitFactor:
            let points = max(0, 5 * score["A", default: 0] + 3 * score["C", default: 0]
                + score["D", default: 0] - 10 * score["Miss", default: 0])
            return ScoreResult(headline: "HF " + String(format: "%.2f", Double(points) / time),
                               detail: "\(points) points ÷ \(formatTime(time))\(countNote)", rating: nil)
        }
    }
}
