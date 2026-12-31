import AVFoundation
import Observation
import ShotTimerCore
import UIKit

/// Runs strings: delay, beep, shots, stop, save, and optionally rest and repeat.
@MainActor @Observable
final class TimerModel {
    enum Phase: Equatable {
        case idle
        /// Start was pressed and the beep hasn't sounded yet.
        case standby
        case running(since: Date)
        /// Between repeated strings.
        case resting(until: Date)
    }

    private(set) var phase = Phase.idle
    private(set) var current: ShotString?
    /// Which repeat this is, from 1.
    private(set) var repetition = 1
    private(set) var drill: Drill?
    var errorMessage: String?
    var microphoneDenied = false

    /// A string left running is stopped after this long, so the microphone doesn't stay on.
    private static let longestString = 300.0
    /// How long to wait for extra shots once the drill's round count is reached.
    private static let extraShotGrace = 1.0

    @ObservationIgnored private let store: AppStore
    @ObservationIgnored private let audio = ShotAudioEngine()
    @ObservationIgnored private var sequence: Task<Void, Never>?
    @ObservationIgnored private var autoStop: Task<Void, Never>?
    @ObservationIgnored private var activeString: UUID?

    init(store: AppStore) { self.store = store }

    var isActive: Bool { phase != .idle }

    func select(_ drill: Drill?) {
        stop()
        self.drill = drill
        current = nil
        if let drill {
            store.settings.parTime = min(max(drill.parTime, TimerSettings.parRange.lowerBound), TimerSettings.parRange.upperBound)
            store.settings.parEnabled = true
        }
    }

    func start() {
        guard phase == .idle else { return }
        phase = .standby
        repetition = 1
        UIApplication.shared.isIdleTimerDisabled = true
        sequence = Task {
            if store.settings.listens, await !AVAudioApplication.requestRecordPermission() {
                guard !Task.isCancelled else { return }
                microphoneDenied = true
                finish()
                return
            }
            guard !Task.isCancelled else { return }
            await beginString()
        }
    }

    /// Ends the string (keeping its shots) and any repeats.
    func stop() {
        guard isActive else { return }
        endString()
        finish()
    }

    // MARK: - Sequence

    private func beginString() async {
        let settings = store.settings
        var rng = SystemRandomNumberGenerator()
        let delay = settings.nextDelay(using: &rng)
        let string = ShotString(date: .now, mode: settings.mode, drill: drill, parTime: settings.activePar)
        current = string
        activeString = string.id
        phase = .standby

        let config = ShotAudioEngine.Config(
            delay: delay, toneFrequency: settings.tone.frequency, volume: settings.volume, parTime: settings.activePar,
            detection: settings.listens ? (settings.threshold, settings.deadTime) : nil)
        do {
            let beep = try await audio.start(
                config,
                onShot: { [weak self] in self?.record($0, for: string.id) },
                onFailure: { [weak self] error in
                    guard let self, self.activeString == string.id else { return }
                    self.stop()
                    self.errorMessage = error.localizedDescription
                })
            guard !Task.isCancelled else { return }
            try await Task.sleep(for: .seconds(max(0, beep.timeIntervalSinceNow)))
            phase = .running(since: beep)

            if !settings.listens, let par = settings.activePar {
                // Nothing to listen for: the string is over once the par beep has finished.
                try await Task.sleep(for: .seconds(par + Beep.duration + 0.2))
                advance()
            } else {
                try await Task.sleep(for: .seconds(Self.longestString))
                stop()
            }
        } catch is CancellationError {
            // stop() or advance() already cleaned up.
        } catch {
            guard activeString == string.id else { return }
            activeString = nil
            errorMessage = error.localizedDescription
            finish()
        }
    }

    private func record(_ time: Double, for id: UUID) {
        guard activeString == id, var string = current else { return }
        string.shots.append(time)
        current = string
        guard let drill, store.settings.stopAtRoundCount, string.shots.count >= drill.rounds else { return }
        autoStop?.cancel()
        autoStop = Task {
            try? await Task.sleep(for: .seconds(Self.extraShotGrace))
            guard !Task.isCancelled else { return }
            advance()
        }
    }

    /// Ends a string that finished by itself, then rests and repeats if there are more to do.
    private func advance() {
        let previous = sequence
        endString()
        guard repetition < store.settings.repeatCount else {
            finish()
            return
        }
        let until = Date(timeIntervalSinceNow: store.settings.restBetween)
        phase = .resting(until: until)
        sequence = Task {
            try? await Task.sleep(for: .seconds(max(0, until.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            repetition += 1
            await beginString()
        }
        previous?.cancel()
    }

    private func endString() {
        autoStop?.cancel()
        audio.stop()
        guard activeString != nil, let string = current else { return }
        activeString = nil
        // Live strings are worth keeping only if something was fired; dry-fire reps count once the beep sounds.
        var started = false
        if case .running = phase { started = true }
        if !string.shots.isEmpty || (started && string.mode == .dryFire) { store.save(string) }
    }

    private func finish() {
        sequence?.cancel()
        sequence = nil
        phase = .idle
        UIApplication.shared.isIdleTimerDisabled = false
    }

    #if DEBUG
    func showDemo() {
        drill = .billDrill
        current = store.history.first
        store.settings.parEnabled = true
        store.settings.parTime = 3
    }
    #endif
}
