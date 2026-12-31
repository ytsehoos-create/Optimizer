import ShotTimerCore
import SwiftUI

struct TimerView: View {
    @Environment(AppStore.self) private var store
    @Environment(TimerModel.self) private var timer
    @State private var scoring: ShotString?

    var body: some View {
        @Bindable var timer = timer
        @Bindable var store = store
        NavigationStack {
            VStack(spacing: 12) {
                if let drill = timer.drill { DrillBanner(drill: drill) }
                Readout(string: shown)
                SummaryRow(string: shown)
                ShotList(string: shown)
                // Hidden during a string to leave room for the shots.
                if !timer.isActive { QuickSettings(settings: $store.settings) }
                startButton
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
            .navigationTitle("Shot Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let shown, !timer.isActive, !shown.shots.isEmpty, store.drill(id: shown.drillID) != nil {
                    Button("Score") { scoring = shown }
                }
            }
            .sheet(item: $scoring) { ScoreSheet(string: $0) }
            .alert("Microphone access is off", isPresented: $timer.microphoneDenied) {
                Button("Open Settings") {
                    UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The timer needs the microphone to hear shots. Dry fire with a par time works without it.")
            }
            .alert("Timer stopped", isPresented: Binding(get: { timer.errorMessage != nil }, set: { if !$0 { timer.errorMessage = nil } })) {
                Button("OK") {}
            } message: {
                Text(timer.errorMessage ?? "")
            }
        }
    }

    /// The saved copy when there is one, so later edits show here too.
    private var shown: ShotString? {
        guard let current = timer.current else { return nil }
        return timer.isActive ? current : store.string(id: current.id)
    }

    private var startButton: some View {
        Button {
            timer.isActive ? timer.stop() : timer.start()
        } label: {
            Text(timer.isActive ? "STOP" : "START")
                .font(.system(size: 34, weight: .heavy))
                .frame(maxWidth: .infinity, minHeight: 88)
                .foregroundStyle(timer.isActive ? .white : Color("OnAccent"))
                .background(timer.isActive ? Color("Stop") : .accentColor, in: .rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact, trigger: timer.isActive)
    }
}

private struct DrillBanner: View {
    @Environment(TimerModel.self) private var timer
    let drill: Drill

    var body: some View {
        HStack {
            NavigationLink { DrillDetail(drill: drill, startDrill: nil) } label: {
                VStack(alignment: .leading) {
                    Text(drill.name).font(.headline).foregroundStyle(.primary)
                    Text("\(drill.rounds) rounds · \(drill.distance)").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "info.circle").foregroundStyle(.tint).accessibilityLabel("Drill instructions")
            }
            .buttonStyle(.plain)
            .disabled(timer.isActive)
            Button("Clear drill", systemImage: "xmark.circle.fill") { timer.select(nil) }
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
                .padding(.leading, 8)
                .disabled(timer.isActive)
        }
        .padding(12)
        .background(.fill.tertiary, in: .rect(cornerRadius: 12))
    }
}

/// The big number: like a hardware timer, it holds the time of the last shot.
private struct Readout: View {
    @Environment(AppStore.self) private var store
    @Environment(TimerModel.self) private var timer

    let string: ShotString?

    var body: some View {
        VStack(spacing: 0) {
            Text(formatTime(string?.total ?? 0))
                .font(.system(size: 96, weight: .bold).monospacedDigit())
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(string?.madePar == false ? Color("Stop") : .primary)
                .accessibilityLabel("Last shot \(formatTime(string?.total ?? 0)) seconds")
            status.font(.title3.weight(.medium)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var status: some View {
        switch timer.phase {
        case .idle:
            if let par = string?.parTime, let made = string?.madePar {
                Text(made ? "Made par \(formatTime(par))" : "Over par \(formatTime(par))")
            } else {
                Text("Ready")
            }
        case .standby:
            Text(prefix + "Stand by…")
        case .running(let since):
            TimelineView(.periodic(from: since, by: 0.1)) { context in
                Text(prefix + String(format: "%.1f s", max(0, context.date.timeIntervalSince(since)))).monospacedDigit()
            }
        case .resting(let until):
            Text("Next string in \(Text(timerInterval: Date.now...max(until, .now), countsDown: true))").monospacedDigit()
        }
    }

    private var prefix: String {
        store.settings.repeatCount > 1 ? "\(timer.repetition) of \(store.settings.repeatCount) · " : ""
    }
}

struct SummaryRow: View {
    let string: ShotString?

    var body: some View {
        HStack {
            item("Shots", string.map { "\($0.shots.count)" })
            item("First", string?.firstShot.map(formatTime))
            item("Avg split", string?.averageSplit.map(formatTime))
            item("Best split", string?.fastestSplit.map(formatTime))
        }
    }

    private func item(_ title: String, _ value: String?) -> some View {
        VStack(spacing: 2) {
            Text(value ?? "–").font(.title2.weight(.semibold).monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct ShotList: View {
    @Environment(TimerModel.self) private var timer
    let string: ShotString?

    var body: some View {
        if let string, !string.shots.isEmpty {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(string.shots.indices, id: \.self) { i in
                            ShotRow(string: string, index: i).padding(.vertical, 7).id(i)
                            Divider()
                        }
                    }
                }
                .onChange(of: string.shots.count) { _, count in
                    if timer.isActive { proxy.scrollTo(count - 1) }
                }
            }
        } else {
            Spacer()
        }
    }
}

struct ShotRow: View {
    let string: ShotString
    let index: Int

    var body: some View {
        HStack {
            Text("\(index + 1)").foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
            Text(formatTime(string.shots[index])).fontWeight(.semibold)
            Spacer()
            Text(index == 0 ? "first shot" : "+" + formatTime(string.split(at: index))).foregroundStyle(.secondary)
        }
        .font(.title3.monospacedDigit())
        .accessibilityElement(children: .combine)
    }
}

private struct QuickSettings: View {
    @Binding var settings: TimerSettings
    @State private var editing: Panel?

    private enum Panel: String, Identifiable { case start, par; var id: Self { self } }

    var body: some View {
        VStack(spacing: 8) {
            Picker("Mode", selection: $settings.mode) {
                Text("Live fire").tag(ShootingMode.live)
                Text("Dry fire").tag(ShootingMode.dryFire)
            }
            .pickerStyle(.segmented)
            HStack {
                chip("Start", settings.startSummary, .start)
                chip("Par", settings.activePar.map { formatTime($0) + " s" } ?? "Off", .par)
            }
        }
        .sheet(item: $editing) { panel in
            NavigationStack {
                Form {
                    switch panel {
                    case .start: StartDelaySection(settings: $settings)
                    case .par: ParSection(settings: $settings)
                    }
                }
                .navigationTitle(panel == .start ? "Start beep" : "Par time")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { editing = nil } }
            }
            .presentationDetents([.medium])
        }
    }

    private func chip(_ title: String, _ value: String, _ panel: Panel) -> some View {
        Button { editing = panel } label: {
            HStack {
                Text(title).foregroundStyle(.secondary)
                Spacer()
                Text(value).fontWeight(.semibold).foregroundStyle(.primary)
            }
            .padding(12)
            .background(.fill.tertiary, in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

extension TimerSettings {
    var startSummary: String {
        switch startMode {
        case .instant: "Instant"
        case .fixed: String(format: "%.1f s", fixedDelay)
        case .random: String(format: "%.1f–%.1f s", min(randomMin, randomMax), max(randomMin, randomMax))
        }
    }
}
