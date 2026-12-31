import AVFoundation
import ShotTimerCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @State private var calibrating = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $store.settings.appearance) {
                        Text("System").tag(Appearance.system)
                        Text("Light").tag(Appearance.light)
                        Text("Dark").tag(Appearance.dark)
                    }
                    .pickerStyle(.segmented)
                }
                StartDelaySection(settings: $store.settings)
                Section("Beep sound") {
                    Picker("Tone", selection: $store.settings.tone) {
                        Text("Low").tag(BeepTone.low)
                        Text("Standard").tag(BeepTone.standard)
                        Text("High").tag(BeepTone.high)
                    }
                    LabeledContent("Volume") {
                        Slider(value: $store.settings.volume, in: 0.1...1).frame(maxWidth: 200)
                            .accessibilityLabel("Beep volume")
                    }
                }
                ParSection(settings: $store.settings)
                Section {
                    Picker("Mode", selection: $store.settings.mode) {
                        Text("Live fire").tag(ShootingMode.live)
                        Text("Dry fire").tag(ShootingMode.dryFire)
                    }
                    if store.settings.mode == .dryFire {
                        Toggle("Time trigger clicks", isOn: $store.settings.detectClicks)
                    }
                    if store.settings.listens {
                        LabeledSlider(title: "Sensitivity", value: $store.settings.sensitivity,
                                      range: TimerSettings.sensitivityRange, step: 0.5, format: "%.1f")
                        LabeledSlider(title: "Echo filter", value: $store.settings.deadTime,
                                      range: TimerSettings.deadTimeRange, step: 0.01, format: "%.2f s")
                        Button("Calibrate with a test shot") { calibrating = true }
                    }
                } header: {
                    Text("Shot detection")
                } footer: {
                    Text(store.settings.listens
                         ? "Raise sensitivity if shots are missed. Lower it, or lengthen the echo filter, if one shot counts twice. Shots closer together than the echo filter count as one."
                         : "Paced by the start and par beeps. The microphone stays off.")
                }
                Section("Strings") {
                    Toggle("Stop at the drill's round count", isOn: $store.settings.stopAtRoundCount)
                    Stepper("Repeat: \(store.settings.repeatCount)×", value: $store.settings.repeatCount, in: 1...50)
                    if store.settings.repeatCount > 1 {
                        LabeledSlider(title: "Rest between", value: $store.settings.restBetween, range: 1...60, step: 1, format: "%.0f s")
                        if store.settings.listens {
                            Text("Repeats need a drill with \"Stop at the drill's round count\" on. Otherwise each string runs until you press Stop.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Safety") {
                    Text("For dry fire, unload, check the chamber and magazine, and keep ammunition out of the room. Always follow the four firearm safety rules and your range's rules.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $calibrating) { CalibrationView() }
        }
    }
}

struct StartDelaySection: View {
    @Binding var settings: TimerSettings

    var body: some View {
        Section("Start delay") {
            Picker("Start delay", selection: $settings.startMode) {
                Text("Instant").tag(StartMode.instant)
                Text("Fixed").tag(StartMode.fixed)
                Text("Random").tag(StartMode.random)
            }
            .pickerStyle(.segmented)
            switch settings.startMode {
            case .instant:
                Text("Beeps as soon as you press Start.").foregroundStyle(.secondary)
            case .fixed:
                LabeledSlider(title: "Delay", value: $settings.fixedDelay, range: TimerSettings.delayRange, step: 0.5, format: "%.1f s")
            case .random:
                LabeledSlider(title: "Shortest", value: $settings.randomMin, range: TimerSettings.delayRange, step: 0.5, format: "%.1f s")
                    .onChange(of: settings.randomMin) { _, new in settings.randomMax = max(settings.randomMax, new) }
                LabeledSlider(title: "Longest", value: $settings.randomMax, range: TimerSettings.delayRange, step: 0.5, format: "%.1f s")
                    .onChange(of: settings.randomMax) { _, new in settings.randomMin = min(settings.randomMin, new) }
            }
        }
    }
}

struct ParSection: View {
    @Binding var settings: TimerSettings

    var body: some View {
        Section {
            if settings.listens {
                Toggle("Second beep at par time", isOn: $settings.parEnabled)
            }
            if settings.activePar != nil {
                Stepper(value: $settings.parTime, in: TimerSettings.parRange, step: 0.1) { value }
                LabeledSlider(title: "Coarse", value: Binding(get: { min(settings.parTime, 20) }, set: { settings.parTime = $0 }),
                              range: 0.5...20, step: 0.5, format: nil)
            }
        } header: {
            Text("Par time")
        } footer: {
            if !settings.listens { Text("Dry fire always uses a par beep unless it is timing trigger clicks.") }
        }
    }

    private var value: some View {
        Text(formatTime(settings.parTime) + " s").font(.title3.weight(.semibold).monospacedDigit())
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                if let format { Text(String(format: format, value)).monospacedDigit().foregroundStyle(.secondary) }
            }
            Slider(value: $value, in: range, step: step).accessibilityLabel(title)
        }
    }
}

/// Measures the background, then a test shot, and sets the sensitivity between them.
private struct CalibrationView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var audio = ShotAudioEngine()
    @State private var step = Step.background
    @State private var level = 0.0
    @State private var ambient = 0.0
    @State private var loudest = 0.0

    private enum Step: Equatable { case background, shot, done(Double), failed(String) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text(message).font(.title3).multilineTextAlignment(.center)
                ProgressView(value: meter).accessibilityLabel("Microphone level")
                switch step {
                case .background, .shot: EmptyView()
                case .done, .failed: Button("Try again") { restart() }.buttonStyle(.bordered)
                }
                Spacer()
            }
            .padding(24)
            .navigationTitle("Calibrate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium])
        .task(id: step) { await run() }
        .onDisappear { audio.stop() }
    }

    private var clicks: Bool { store.settings.mode == .dryFire }

    private var message: String {
        switch step {
        case .background: "Measuring background noise. Stay quiet for three seconds."
        case .shot: clicks ? "Now press the trigger once on an empty, checked firearm."
                           : "Now fire one round, when it is safe, with the phone where you'll keep it."
        case .done(let value): "Sensitivity set to \(String(format: "%.1f", value))."
        case .failed(let reason): reason
        }
    }

    /// -60...0 dB as 0...1.
    private var meter: Double { min(1, max(0, 1 + 20 * log10(max(level, 1e-4)) / 60)) }

    private func restart() {
        ambient = 0
        loudest = 0
        step = .background
    }

    private func run() async {
        switch step {
        case .background:
            guard await AVAudioApplication.requestRecordPermission() else {
                step = .failed("Microphone access is off. Turn it on for Shot Timer in the Settings app.")
                return
            }
            guard !Task.isCancelled else { return }
            do {
                try await audio.startMeter(onLevel: received, onFailure: { step = .failed($0.localizedDescription) })
                // The input can pop as it starts, so drop the first half second.
                try await Task.sleep(for: .seconds(0.5))
                ambient = 0
                try await Task.sleep(for: .seconds(3))
                step = .shot
            } catch is CancellationError {
                audio.stop()
            } catch {
                step = .failed(error.localizedDescription)
            }
        case .shot:
            // Wait for something clearly louder than the background, then let its peak arrive.
            while !Task.isCancelled, loudest < max(ambient * 3.2, clicks ? 0.01 : 0.1) {
                try? await Task.sleep(for: .seconds(0.05))
            }
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }
            if let value = Sensitivity.calibrated(ambientPeak: ambient, shotPeak: loudest, mode: store.settings.mode) {
                store.settings.sensitivity = value
                step = .done(value)
            } else {
                step = .failed("That didn't stand out from the background. Move the phone closer and try again.")
            }
        case .done, .failed:
            audio.stop()
            level = 0
        }
    }

    private func received(_ peak: Double) {
        level = peak
        switch step {
        case .background: ambient = max(ambient, peak)
        case .shot: loudest = max(loudest, peak)
        case .done, .failed: break
        }
    }
}
