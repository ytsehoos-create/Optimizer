import CoreTransferable
import ShotTimerCore
import SwiftUI
import UniformTypeIdentifiers

struct HistoryView: View {
    @Environment(AppStore.self) private var store
    @State private var drillName: String?

    var body: some View {
        NavigationStack {
            List {
                ForEach(days, id: \.day) { day in
                    Section(day.day.formatted(date: .abbreviated, time: .omitted)) {
                        ForEach(day.strings) { string in
                            NavigationLink(value: string.id) { StringRow(string: string) }
                        }
                        .onDelete { store.delete(strings: Set($0.map { day.strings[$0].id })) }
                    }
                }
            }
            .overlay {
                if store.history.isEmpty {
                    ContentUnavailableView("No strings yet", systemImage: "timer",
                                           description: Text("Strings you shoot are saved here automatically."))
                } else if filtered.isEmpty {
                    ContentUnavailableView("No runs of this drill", systemImage: "target")
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: UUID.self) { StringDetail(id: $0) }
            .toolbar {
                if !store.history.isEmpty {
                    Menu("Filter", systemImage: "line.3.horizontal.decrease.circle") {
                        Picker("Drill", selection: $drillName) {
                            Text("All strings").tag(String?.none)
                            ForEach(Set(store.history.compactMap(\.drillName)).sorted(), id: \.self) { Text($0).tag(String?.some($0)) }
                        }
                    }
                    ShareLink(item: HistoryCSV(strings: filtered), preview: SharePreview("Shot timer history"))
                }
            }
        }
    }

    private var filtered: [ShotString] {
        drillName == nil ? store.history : store.history.filter { $0.drillName == drillName }
    }

    private var days: [(day: Date, strings: [ShotString])] {
        Dictionary(grouping: filtered) { Calendar.current.startOfDay(for: $0.date) }
            .map { (day: $0.key, strings: $0.value) }
            .sorted { $0.day > $1.day }
    }
}

private struct HistoryCSV: Transferable {
    let strings: [ShotString]
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data(CSVExport.csv($0.strings).utf8) }
            .suggestedFileName("shot-timer.csv")
    }
}

struct StringRow: View {
    @Environment(AppStore.self) private var store
    let string: ShotString

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(string.drillName ?? (string.mode == .live ? "Live fire" : "Dry fire")).font(.headline)
                Text(caption).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(string.total.map(formatTime) ?? "–").font(.title3.weight(.semibold).monospacedDigit())
                if let result = store.drill(id: string.drillID)?.result(for: string) {
                    Text([result.headline, result.rating].compactMap { $0 }.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        let time = string.date.formatted(date: .omitted, time: .shortened)
        if string.shots.isEmpty { return "\(time) · par rep\(string.parTime.map { " " + formatTime($0) + " s" } ?? "")" }
        return "\(time) · \(string.shots.count) shot\(string.shots.count == 1 ? "" : "s")"
    }
}

private struct StringDetail: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var scoring: ShotString?
    @State private var note = ""

    var body: some View {
        if let string = store.string(id: id) {
            let drill = store.drill(id: string.drillID)
            List {
                Section {
                    LabeledContent("Total") {
                        Text(string.total.map(formatTime) ?? "–").font(.largeTitle.bold().monospacedDigit()).foregroundStyle(.primary)
                    }
                    if let par = string.parTime {
                        LabeledContent("Par \(formatTime(par))", value: string.madePar.map { $0 ? "Made" : "Over" } ?? "–")
                    }
                    SummaryRow(string: string)
                }
                if let drill, !string.shots.isEmpty {
                    Section("Score") {
                        if let result = drill.result(for: string) {
                            LabeledContent(result.headline, value: result.rating ?? "")
                            Text(result.detail).foregroundStyle(.secondary)
                        }
                        Button(string.score == nil ? "Enter hits" : "Edit hits") { scoring = string }
                    }
                }
                if !string.shots.isEmpty {
                    Section {
                        ForEach(string.shots.indices, id: \.self) { ShotRow(string: string, index: $0) }
                            .onDelete { offsets in
                                var edited = string
                                edited.shots.remove(atOffsets: offsets)
                                store.save(edited)
                            }
                    } header: {
                        Text("Shots")
                    } footer: {
                        Text("Swipe to remove an echo or a neighbor's shot.")
                    }
                }
                Section("Note") {
                    TextField("Gun, ammo, conditions…", text: $note, axis: .vertical)
                }
            }
            .navigationTitle(string.drillName ?? "String")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $scoring) { ScoreSheet(string: $0) }
            .onAppear { note = string.note }
            .onDisappear {
                guard var saved = store.string(id: id), saved.note != note else { return }
                saved.note = note
                store.save(saved)
            }
        } else {
            ContentUnavailableView("String deleted", systemImage: "trash")
        }
    }
}

struct ScoreSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var string: ShotString

    init(string: ShotString) {
        var string = string
        string.score = string.score ?? [:]
        _string = State(initialValue: string)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let drill = store.drill(id: string.drillID) {
                    Section {
                        ForEach(drill.scoreFields, id: \.self) { field in
                            Stepper(value: count(field), in: 0...99) {
                                LabeledContent(field, value: "\(string.score?[field] ?? 0)")
                            }
                        }
                    }
                    if let result = drill.result(for: string) {
                        Section("Result") {
                            LabeledContent(result.headline, value: result.rating ?? "")
                            Text(result.detail).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Score")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.save(string)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func count(_ field: String) -> Binding<Int> {
        Binding(get: { string.score?[field] ?? 0 }, set: { string.score?[field] = $0 })
    }
}
