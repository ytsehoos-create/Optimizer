@preconcurrency import AVFoundation
import ShotTimerCore

/// Plays the beeps and listens for shots on one audio engine, so both share the host clock.
///
/// Everything runs on `queue`, except the tap callback, which runs on an audio
/// thread and only touches the `Listener` it owns. Callbacks arrive on the main queue.
final class ShotAudioEngine: @unchecked Sendable {
    struct Config {
        var delay: Double
        var toneFrequency: Double
        var volume: Double
        var parTime: Double?
        /// Nil when the microphone isn't needed.
        var detection: (threshold: Double, deadTime: Double)?
    }

    enum Failure: LocalizedError {
        case noInput, interrupted
        var errorDescription: String? {
            switch self {
            case .noInput: "No microphone is available."
            case .interrupted: "Audio was interrupted, so the string was stopped."
            }
        }
    }

    private let queue = DispatchQueue(label: "ShotAudioEngine")
    private var engine: AVAudioEngine?
    private var observers: [NSObjectProtocol] = []

    /// Schedules the beeps and starts listening. Returns when the start beep will be heard.
    func start(_ config: Config,
               onShot: @escaping @MainActor (Double) -> Void,
               onFailure: @escaping @MainActor (Error) -> Void) async throws -> Date {
        try await onQueue {
            self.tearDown()
            do {
                return try self.startString(config, onShot: onShot, onFailure: onFailure)
            } catch {
                self.tearDown()
                throw error
            }
        }
    }

    /// Reports the peak level of each microphone buffer, for calibration.
    func startMeter(onLevel: @escaping @MainActor (Double) -> Void,
                    onFailure: @escaping @MainActor (Error) -> Void) async throws {
        try await onQueue {
            self.tearDown()
            do {
                try self.configureSession(listening: true)
                let engine = AVAudioEngine()
                try self.installTap(on: engine) { samples, _ in
                    let peak = samples.reduce(0) { max($0, abs($1)) }
                    DispatchQueue.main.async { onLevel(Double(peak)) }
                }
                try self.run(engine, onFailure: onFailure)
            } catch {
                self.tearDown()
                throw error
            }
        }
    }

    func stop() {
        queue.async { self.tearDown() }
    }

    // MARK: - On `queue`

    private func startString(_ config: Config, onShot: @escaping @MainActor (Double) -> Void,
                             onFailure: @escaping @MainActor (Error) -> Void) throws -> Date {
        try configureSession(listening: config.detection != nil)
        let session = AVAudioSession.sharedInstance()
        let engine = AVAudioEngine()

        let player = AVAudioPlayerNode()
        let rate = session.sampleRate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let beep = Self.beepBuffer(config, format: format) else { throw Failure.noInput }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)

        // The beep is only scheduled once the engine runs, so the tap is given the clock afterwards.
        let listener = Listener()
        if config.detection != nil {
            try installTap(on: engine) { samples, hostSeconds in
                let shots = listener.process(samples, capturedAt: hostSeconds)
                guard !shots.isEmpty else { return }
                DispatchQueue.main.async { shots.forEach { onShot($0) } }
            }
        }
        try run(engine, onFailure: onFailure)
        player.play()

        let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
        // Even an "instant" start needs a moment for the buffer to reach the hardware.
        let beepAt = now + max(config.delay, 0.1)
        for offset in [0, config.parTime].compactMap({ $0 }) {
            player.scheduleBuffer(beep, at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: beepAt + offset)))
        }

        if let detection = config.detection {
            let clock = StringClock(beepScheduledAt: beepAt, outputLatency: session.outputLatency, inputLatency: session.inputLatency)
            let windows = [0, config.parTime].compactMap { $0 }.map(Beep.window(startingAt:))
            let detector = ShotDetector(
                config: .init(threshold: detection.threshold, deadTime: detection.deadTime, ignoreBefore: 0.1,
                              beepWindows: windows, beepFrequency: config.toneFrequency),
                sampleRate: engine.inputNode.outputFormat(forBus: 0).sampleRate)
            listener.begin(detector, clock: clock)
        }
        return Date(timeIntervalSinceNow: beepAt + session.outputLatency - now)
    }

    private func configureSession(listening: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if listening {
            // Measurement mode turns off automatic gain, which would otherwise squash and shift shot levels.
            // A2DP keeps the beep in Bluetooth hearing protection while the phone's own mic listens.
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try session.setCategory(.playback, mode: .default)
        }
        try session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
    }

    private func installTap(on engine: AVAudioEngine,
                            handler: @escaping (UnsafeBufferPointer<Float>, Double) -> Void) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure.noInput }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, when in
            guard when.isHostTimeValid, let channel = buffer.floatChannelData?[0] else { return }
            handler(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)),
                    AVAudioTime.seconds(forHostTime: when.hostTime))
        }
    }

    private func run(_ engine: AVAudioEngine, onFailure: @escaping @MainActor (Error) -> Void) throws {
        engine.prepare()
        try engine.start()
        self.engine = engine

        let fail: @Sendable (Notification) -> Void = { [weak self, weak engine] note in
            let interrupted = note.name == AVAudioSession.interruptionNotification
            if interrupted,
               note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt != AVAudioSession.InterruptionType.began.rawValue { return }
            self?.queue.async {
                // Ignore notices about an engine that has since been replaced, or that kept running.
                guard let self, let engine, self.engine === engine,
                      interrupted || !engine.isRunning else { return }
                self.tearDown()
                DispatchQueue.main.async { onFailure(Failure.interrupted) }
            }
        }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil, using: fail),
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil, using: fail),
        ]
    }

    private func tearDown() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let engine else { return }
        engine.stop()
        self.engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func beepBuffer(_ config: Config, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let samples = Beep.samples(frequency: config.toneFrequency, volume: config.volume, sampleRate: format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = buffer.frameCapacity
        for (i, s) in samples.enumerated() { channel[i] = s }
        return buffer
    }

    private func onQueue<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result(catching: work)) }
        }
    }
}

/// Hands the detector from the setup queue to the audio callback.
private final class Listener: @unchecked Sendable {
    private let lock = NSLock()
    private var detector: ShotDetector?
    private var clock: StringClock?

    func begin(_ detector: ShotDetector, clock: StringClock) {
        lock.withLock {
            self.detector = detector
            self.clock = clock
        }
    }

    func process(_ samples: UnsafeBufferPointer<Float>, capturedAt hostSeconds: Double) -> [Double] {
        lock.withLock {
            guard let clock else { return [] }
            return detector?.process(samples, startTime: clock.elapsed(atCapture: hostSeconds)) ?? []
        }
    }
}
