import XCTest
@testable import ShotTimerCore

final class DetectorTests: XCTestCase {
    let rate = 48_000.0

    struct Noise: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return (state >> 33) ^ (state << 31)
        }
    }

    /// Background noise with bursts added, clipped like a phone microphone.
    func track(seconds: Double, ambient: Double = 0.005, bursts: [(at: Double, level: Double, decay: Double)] = []) -> [Float] {
        var rng = Noise(state: 42)
        var out = (0..<Int(seconds * rate)).map { _ in Double.random(in: -ambient...ambient, using: &rng) }
        for b in bursts {
            let start = Int((b.at * rate).rounded())
            for i in start..<min(out.count, start + Int(b.decay * 8 * rate)) {
                let envelope = b.level * exp(-Double(i - start) / rate / b.decay)
                out[i] += envelope * Double.random(in: -1...1, using: &rng)
            }
        }
        return out.map { Float(max(-1, min(1, $0))) }
    }

    func add(beepAt time: Double, level: Double, frequency: Double = 2900, clip: Double = 1, to track: inout [Float]) {
        for (i, s) in Beep.samples(frequency: frequency, volume: level, sampleRate: rate).enumerated() {
            let n = Int(time * rate) + i
            if track.indices.contains(n) { track[n] = max(Float(-clip), min(Float(clip), track[n] + s)) }
        }
    }

    func detect(_ track: [Float], _ config: ShotDetector.Config, chunk: Int = 4800) -> [Double] {
        var detector = ShotDetector(config: config, sampleRate: rate)
        var shots: [Double] = []
        for start in stride(from: 0, to: track.count, by: chunk) {
            track[start..<min(start + chunk, track.count)].withUnsafeBufferPointer {
                shots += detector.process($0, startTime: Double(start) / rate)
            }
        }
        return shots
    }

    func assertTimes(_ got: [Double], _ want: [Double], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(got.count, want.count, "got \(got)", file: file, line: line)
        for (g, w) in zip(got, want) { XCTAssertEqual(g, w, accuracy: 0.002, file: file, line: line) }
    }

    let live = Sensitivity.threshold(for: 5, mode: .live)

    func testBillDrillTimesAreAccurate() {
        let times = [1.5, 1.7, 1.88, 2.09, 2.27, 2.47]
        let t = track(seconds: 4, bursts: times.map { ($0, 3, 0.02) })
        assertTimes(detect(t, .init(threshold: live)), times)
    }

    func testBufferSizeDoesNotChangeResults() {
        let t = track(seconds: 2, bursts: [(0.5, 2, 0.02), (0.7, 2, 0.02)])
        XCTAssertEqual(detect(t, .init(threshold: live), chunk: 333), detect(t, .init(threshold: live), chunk: 9600))
    }

    func testEchoesAreRejected() {
        // Strong slap echo inside the dead time, quieter one after it.
        let t = track(seconds: 3, bursts: [(1, 3, 0.02), (1.05, 0.9, 0.02), (1.1, 0.25, 0.03),
                                           (1.4, 3, 0.02), (1.45, 0.9, 0.02), (1.5, 0.25, 0.03)])
        assertTimes(detect(t, .init(threshold: 0.1)), [1, 1.4])
    }

    func testFastSplitsAfterClippedShotAreKept() {
        let t = track(seconds: 2, bursts: [(1, 5, 0.015), (1.11, 5, 0.015), (1.22, 5, 0.015)])
        assertTimes(detect(t, .init(threshold: live)), [1, 1.11, 1.22])
    }

    func testReverbTailGivesOneShot() {
        let t = track(seconds: 3, bursts: [(1, 1.5, 0.25)])
        assertTimes(detect(t, .init(threshold: 0.1)), [1])
    }

    func testSteadyNoiseAboveThresholdIsNotAShot() {
        var config = ShotDetector.Config(threshold: 0.1)
        config.ignoreBefore = 0.2
        XCTAssertEqual(detect(track(seconds: 5, ambient: 0.4), config), [])
    }

    func testQuietNoisesStayBelowThreshold() {
        XCTAssertEqual(detect(track(seconds: 2, bursts: [(1, 0.1, 0.02)]), .init(threshold: live)), [])
    }

    func testDryFireClick() {
        let t = track(seconds: 2, ambient: 0.001, bursts: [(1.2, 0.12, 0.002)])
        assertTimes(detect(t, .init(threshold: Sensitivity.threshold(for: 5, mode: .dryFire))), [1.2])
    }

    func testOwnBeepsAreNotShotsAtAnyToneOrSensitivity() {
        for tone in BeepTone.allCases {
            for (level, clip) in [(0.1, 1.0), (0.6, 1.0), (1.0, 0.7)] {
                for threshold in [0.003, 0.05, 0.3] {
                    var t = track(seconds: 4, ambient: 0.0005)
                    add(beepAt: 0, level: level, frequency: tone.frequency, clip: clip, to: &t)
                    add(beepAt: 2.5, level: level, frequency: tone.frequency, clip: clip, to: &t)
                    let config = ShotDetector.Config(threshold: threshold, ignoreBefore: 0.1,
                                                     beepWindows: [Beep.window(startingAt: 0), Beep.window(startingAt: 2.5)],
                                                     beepFrequency: tone.frequency)
                    XCTAssertEqual(detect(t, config), [], "\(tone) level \(level) clip \(clip) threshold \(threshold)")
                }
            }
        }
    }

    func testShotDuringParBeepIsStillTimed() {
        var t = track(seconds: 4, bursts: [(1.5, 3, 0.02), (2.62, 3, 0.02)])
        add(beepAt: 2.5, level: 0.5, to: &t)
        let config = ShotDetector.Config(threshold: live, beepWindows: [Beep.window(startingAt: 2.5)])
        assertTimes(detect(t, config), [1.5, 2.62])
    }

    func testClockRemovesBothLatencies() {
        let clock = StringClock(beepScheduledAt: 100, outputLatency: 0.02, inputLatency: 0.01)
        XCTAssertEqual(clock.elapsed(atCapture: 101.53), 1.5, accuracy: 1e-9)
    }
}
