import Foundation

/// One recorded run: the shot times after a single start beep.
public struct ShotString: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var date: Date
    public var mode: ShootingMode
    public var drillID: String?
    public var drillName: String?
    /// Seconds after the beep, ascending.
    public var shots: [Double]
    public var parTime: Double?
    /// Hits and misses the shooter entered, keyed by the drill's score fields.
    public var score: [String: Int]?
    public var note = ""

    public init(date: Date, mode: ShootingMode, drill: Drill? = nil, shots: [Double] = [], parTime: Double? = nil) {
        self.date = date
        self.mode = mode
        drillID = drill?.id
        drillName = drill?.name
        self.shots = shots
        self.parTime = parTime
    }

    public var firstShot: Double? { shots.first }
    public var total: Double? { shots.last }
    /// Gaps between consecutive shots; one fewer than `shots`.
    public var splits: [Double] { zip(shots.dropFirst(), shots).map { $0 - $1 } }
    public var fastestSplit: Double? { splits.min() }
    public var averageSplit: Double? {
        splits.isEmpty ? nil : splits.reduce(0, +) / Double(splits.count)
    }
    public var madePar: Bool? {
        guard let parTime, let total else { return nil }
        return total <= parTime
    }

    /// Time since the previous shot, or since the beep for the first one.
    public func split(at index: Int) -> Double {
        index == 0 ? shots[0] : shots[index] - shots[index - 1]
    }
}

public func formatTime(_ seconds: Double) -> String { String(format: "%.2f", seconds) }

public enum CSVExport {
    public static func csv(_ strings: [ShotString]) -> String {
        let iso = ISO8601DateFormatter()
        var rows = ["date,mode,drill,par,shot,time,split,note"]
        for s in strings {
            let head = [iso.string(from: s.date), s.mode.rawValue, quote(s.drillName ?? ""),
                        s.parTime.map(formatTime) ?? ""]
            if s.shots.isEmpty {
                rows.append((head + ["", "", "", quote(s.note)]).joined(separator: ","))
            }
            for (i, t) in s.shots.enumerated() {
                rows.append((head + ["\(i + 1)", formatTime(t), formatTime(s.split(at: i)), quote(s.note)])
                    .joined(separator: ","))
            }
        }
        return rows.joined(separator: "\n") + "\n"
    }

    private static func quote(_ text: String) -> String {
        // A leading apostrophe stops spreadsheets from running text such as "=..." as a formula.
        let safe = text.first.map { "=+-@\t\r".contains($0) } == true ? "'" + text : text
        guard safe.contains(where: { ",\"\n\r".contains($0) }) else { return safe }
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
