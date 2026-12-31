import XCTest
@testable import ShotTimerCore

final class ModelTests: XCTestCase {
    func run(_ shots: [Double], _ drill: Drill, _ score: [String: Int]) -> ScoreResult? {
        var s = ShotString(date: .now, mode: .live, drill: drill, shots: shots)
        s.score = score
        return drill.result(for: s)
    }

    func testSplitsAndSummary() {
        let s = ShotString(date: .now, mode: .live, shots: [1.5, 1.75, 2.25], parTime: 2)
        XCTAssertEqual(s.splits, [0.25, 0.5])
        XCTAssertEqual(s.averageSplit, 0.375)
        XCTAssertEqual(s.fastestSplit, 0.25)
        XCTAssertEqual(s.madePar, false)
        XCTAssertEqual(s.split(at: 0), 1.5)
        let empty = ShotString(date: .now, mode: .live, parTime: 2)
        XCTAssertNil(empty.total); XCTAssertNil(empty.averageSplit); XCTAssertNil(empty.madePar)
        XCTAssertEqual(empty.splits, [])
    }

    func testDelays() {
        var rng = SystemRandomNumberGenerator()
        var s = TimerSettings()
        s.randomMin = 4; s.randomMax = 2 // reversed on purpose
        let draws = (0..<500).map { _ in s.nextDelay(using: &rng) }
        XCTAssertTrue(draws.allSatisfy { (2...4).contains($0) })
        XCTAssertGreaterThan(draws.max()! - draws.min()!, 1.5)
        s.startMode = .fixed; s.fixedDelay = 3.5
        XCTAssertEqual(s.nextDelay(using: &rng), 3.5)
        s.startMode = .instant
        XCTAssertEqual(s.nextDelay(using: &rng), 0)
    }

    func testDryFireAlwaysHasPar() {
        var s = TimerSettings()
        XCTAssertNil(s.activePar)
        s.mode = .dryFire
        XCTAssertEqual(s.activePar, 3)
        XCTAssertFalse(s.listens)
        s.detectClicks = true
        XCTAssertNil(s.activePar)
    }

    func testSettingsFromOlderVersionKeepSavedValues() throws {
        let s = TimerSettings.decode(Data(#"{"parTime": 1.8, "appearance": "dark", "retired": 1}"#.utf8))
        XCTAssertEqual(s.parTime, 1.8)
        XCTAssertEqual(s.appearance, .dark)
        XCTAssertEqual(s.randomMax, 5)
        XCTAssertEqual(TimerSettings.decode(Data("junk".utf8)), TimerSettings())
        var full = TimerSettings(); full.volume = 0.4; full.parEnabled = true
        XCTAssertEqual(TimerSettings.decode(try JSONEncoder().encode(full)), full)
    }

    func testCalibrationSeparatesShotFromNoise() throws {
        for mode in ShootingMode.allCases {
            let (ambient, shot) = mode == .live ? (0.03, 0.9) : (0.004, 0.1)
            let value = try XCTUnwrap(Sensitivity.calibrated(ambientPeak: ambient, shotPeak: shot, mode: mode))
            let threshold = Sensitivity.threshold(for: value, mode: mode)
            XCTAssertTrue(threshold > ambient && threshold < shot)
        }
        XCTAssertNil(Sensitivity.calibrated(ambientPeak: 0.3, shotPeak: 0.4, mode: .live))
        XCTAssertNil(Sensitivity.calibrated(ambientPeak: 0.0001, shotPeak: 0.002, mode: .live), "too quiet for the live range")
    }

    func testLibraryIsComplete() {
        XCTAssertEqual(Drill.library.count, 5)
        XCTAssertEqual(Set(Drill.library.map(\.id)).count, 5)
        for d in Drill.library {
            XCTAssertFalse(d.steps.isEmpty || d.setup.isEmpty || d.scoringNotes.isEmpty, d.name)
            XCTAssertEqual(d.tiers.map(\.under), d.tiers.map(\.under).sorted(), d.name)
        }
    }

    func testFASTPenaltiesAndRating() {
        let shots = [1.5, 2, 4, 4.2, 4.4, 4.6]
        XCTAssertEqual(run(shots, .fast, [:])?.rating, "Expert")
        let r = run(shots, .fast, ["Card misses": 1, "Circle misses": 1])
        XCTAssertEqual(r?.headline, "7.60")
        XCTAssertEqual(r?.rating, "Intermediate")
        XCTAssertEqual(run([12, 13, 14, 15, 16, 17], .fast, [:])?.rating, "Novice")
    }

    func testCleanScoring() {
        let shots = [1.3, 1.6, 1.9, 2.2, 2.5, 2.8]
        XCTAssertEqual(run(shots, .billDrill, ["Misses": 0])?.rating, "Standard")
        XCTAssertEqual(run(shots, .billDrill, ["Misses": 1])?.headline, "Not clean")
        XCTAssertNil(run(Array(shots.prefix(3)), .billDrill, [:])?.rating, "an incomplete run must not be rated")
    }

    func testHitFactor() {
        let shots = (1...12).map { Double($0) * 0.5 + 2 } // 8.0 s
        XCTAssertEqual(run(shots, .elPresidente, ["A": 10, "C": 2])?.headline, "HF 7.00")
        XCTAssertEqual(run(shots, .elPresidente, ["Miss": 12])?.headline, "HF 0.00")
    }

    func testCSV() {
        var s = ShotString(date: Date(timeIntervalSince1970: 0), mode: .live, drill: .billDrill, shots: [1.5, 1.75], parTime: 3)
        s.note = "=1+1, \"hot\""
        XCTAssertEqual(CSVExport.csv([s]), """
            date,mode,drill,par,shot,time,split,note
            1970-01-01T00:00:00Z,live,Bill Drill,3.00,1,1.50,1.50,"'=1+1, ""hot""\"
            1970-01-01T00:00:00Z,live,Bill Drill,3.00,2,1.75,0.25,"'=1+1, ""hot""\"

            """)
    }

    func testArchiveRoundTripAndCorruptFileIsKept() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let archive = Archive<[Drill]>(url: dir.appendingPathComponent("a.json"))
        XCTAssertNil(archive.load())
        try archive.save(Drill.library)
        XCTAssertEqual(archive.load(), Drill.library)
        try Data("broken".utf8).write(to: archive.url)
        XCTAssertNil(archive.load())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 1)
    }
}
