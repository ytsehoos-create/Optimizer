import ShotTimerCore
import SwiftUI

struct DrillsView: View {
    @Environment(AppStore.self) private var store
    let startDrill: (Drill) -> Void
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List {
                Section("Top 5 drills") { ForEach(Drill.library) { row($0) } }
                Section("My drills") {
                    ForEach(store.customDrills) { row($0) }
                        .onDelete { $0.map { store.customDrills[$0] }.forEach(store.delete) }
                    Button("Add a drill", systemImage: "plus") { adding = true }
                }
            }
            .navigationTitle("Drills")
            .navigationDestination(for: Drill.self) { DrillDetail(drill: $0, startDrill: startDrill) }
            .sheet(isPresented: $adding) { DrillEditor() }
        }
    }

    private func row(_ drill: Drill) -> some View {
        NavigationLink(value: drill) {
            VStack(alignment: .leading, spacing: 4) {
                Text(drill.name).font(.headline)
                if !drill.summary.isEmpty { Text(drill.summary).font(.subheadline).foregroundStyle(.secondary) }
                Text("\(drill.rounds) rounds · \(drill.distance) · par \(formatTime(drill.parTime)) s")
                    .font(.footnote.weight(.medium)).monospacedDigit()
            }
            .padding(.vertical, 4)
        }
    }
}

struct DrillDetail: View {
    @Environment(AppStore.self) private var store
    let drill: Drill
    /// Nil when the drill is already loaded in the timer.
    let startDrill: ((Drill) -> Void)?

    var body: some View {
        List {
            Section {
                if !drill.summary.isEmpty { Text(drill.summary) }
                if !drill.background.isEmpty { Text(drill.background).foregroundStyle(.secondary) }
            }
            Section("Setup") {
                LabeledContent("Distance", value: drill.distance)
                LabeledContent("Target", value: drill.target)
                LabeledContent("Rounds", value: "\(drill.rounds)")
                LabeledContent("Start", value: drill.startPosition)
                LabeledContent("Par time", value: formatTime(drill.parTime) + " s")
                ForEach(drill.setup, id: \.self) { Text($0) }
            }
            Section("Instructions") {
                ForEach(Array(drill.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(i + 1)").font(.headline).foregroundStyle(.tint)
                        Text(step)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !drill.scoringNotes.isEmpty || !drill.tiers.isEmpty {
                Section("Scoring") {
                    if !drill.scoringNotes.isEmpty { Text(drill.scoringNotes) }
                    ForEach(Array(drill.tiers.enumerated()), id: \.offset) { i, tier in
                        // The last band can be open-ended: "10 s or more".
                        LabeledContent(tier.name, value: tier.under < 1000 ? "under \(formatTime(tier.under)) s"
                                       : "\(formatTime(drill.tiers[max(i - 1, 0)].under)) s or more")
                    }
                }
            }
            if !drill.skills.isEmpty {
                Section("Builds") { Text(drill.skills.joined(separator: " · ")) }
            }
            let runs = store.runs(of: drill)
            if !runs.isEmpty {
                Section("Your runs") {
                    LabeledContent("Runs", value: "\(runs.count)")
                    // Only full-length runs compare fairly.
                    if let best = runs.filter({ $0.shots.count == drill.rounds }).compactMap(\.total).min() {
                        LabeledContent("Fastest raw time", value: formatTime(best) + " s")
                    }
                    ForEach(runs.prefix(5)) { StringRow(string: $0) }
                }
            }
        }
        .navigationTitle(drill.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let startDrill {
                Button { startDrill(drill) } label: {
                    Text("Use this drill").font(.headline).foregroundStyle(Color("OnAccent"))
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .padding()
                .background(.bar)
            }
        }
    }
}

private struct DrillEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var distance = "7 yards"
    @State private var target = "One silhouette"
    @State private var start = "Holstered, facing the target"
    @State private var rounds = 6
    @State private var par = 3.0
    @State private var steps = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Section("Setup") {
                    TextField("Distance", text: $distance)
                    TextField("Target", text: $target)
                    TextField("Start position", text: $start)
                    Stepper("Rounds: \(rounds)", value: $rounds, in: 1...99)
                    Stepper("Par: \(formatTime(par)) s", value: $par, in: TimerSettings.parRange, step: 0.1)
                }
                Section("Instructions, one step per line") {
                    TextField("Steps", text: $steps, axis: .vertical).lineLimit(4...)
                }
            }
            .navigationTitle("New drill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.save(Drill(name: trimmedName, summary: "", distance: distance, target: target, rounds: rounds,
                                         startPosition: start,
                                         steps: steps.split(whereSeparator: \.isNewline).map(String.init), parTime: par))
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}
