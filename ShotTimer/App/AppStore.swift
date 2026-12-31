import Foundation
import Observation
import ShotTimerCore

/// Settings, saved strings and custom drills. Everything stays on the device.
@MainActor @Observable
final class AppStore {
    var settings: TimerSettings {
        didSet {
            guard settings != oldValue, let data = try? JSONEncoder().encode(settings) else { return }
            UserDefaults.standard.set(data, forKey: "settings")
        }
    }
    /// Newest first.
    private(set) var history: [ShotString]
    private(set) var customDrills: [Drill]
    var saveError: String?

    @ObservationIgnored private let historyFile = Archive<[ShotString]>(url: .documentsDirectory.appending(path: "history.json"))
    @ObservationIgnored private let drillsFile = Archive<[Drill]>(url: .documentsDirectory.appending(path: "drills.json"))
    @ObservationIgnored private var isDemo = false

    init() {
        settings = TimerSettings.decode(UserDefaults.standard.data(forKey: "settings") ?? Data())
        history = historyFile.load() ?? []
        customDrills = drillsFile.load() ?? []
    }

    var drills: [Drill] { Drill.library + customDrills }
    func drill(id: String?) -> Drill? { drills.first { $0.id == id } }
    func runs(of drill: Drill) -> [ShotString] { history.filter { $0.drillID == drill.id } }

    func string(id: UUID) -> ShotString? { history.first { $0.id == id } }

    /// Adds the string, or replaces the saved one with the same id.
    func save(_ string: ShotString) {
        if let i = history.firstIndex(where: { $0.id == string.id }) {
            history[i] = string
        } else {
            history.insert(string, at: 0)
        }
        persist(history, to: historyFile)
    }

    func delete(strings ids: Set<UUID>) {
        history.removeAll { ids.contains($0.id) }
        persist(history, to: historyFile)
    }

    func save(_ drill: Drill) {
        if let i = customDrills.firstIndex(where: { $0.id == drill.id }) {
            customDrills[i] = drill
        } else {
            customDrills.append(drill)
        }
        persist(customDrills, to: drillsFile)
    }

    func delete(_ drill: Drill) {
        customDrills.removeAll { $0.id == drill.id }
        persist(customDrills, to: drillsFile)
    }

    private func persist<T: Codable>(_ value: T, to file: Archive<T>) {
        guard !isDemo else { return }
        do { try file.save(value) } catch { saveError = error.localizedDescription }
    }

    #if DEBUG
    func loadDemoData() {
        isDemo = true
        var bill = ShotString(date: .now, mode: .live, drill: .billDrill, shots: [1.42, 1.67, 1.91, 2.18, 2.41, 2.66], parTime: 3)
        bill.score = ["Misses": 0]
        var fast = ShotString(date: .now.addingTimeInterval(-900), mode: .live, drill: .fast,
                              shots: [1.71, 2.24, 4.46, 4.75, 5.01, 5.3], parTime: 7)
        fast.score = ["Card misses": 0, "Circle misses": 1]
        let free = ShotString(date: .now.addingTimeInterval(-90_000), mode: .live, shots: [1.88, 2.31])
        history = [bill, fast, free]
    }
    #endif
}
