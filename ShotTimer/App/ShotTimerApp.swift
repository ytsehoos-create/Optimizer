import ShotTimerCore
import SwiftUI

@main
struct ShotTimerApp: App {
    @State private var store: AppStore
    @State private var timer: TimerModel
    @State private var tab: Tab
    @Environment(\.scenePhase) private var scenePhase

    enum Tab: String { case timer, drills, history, settings }

    init() {
        let store = AppStore()
        let timer = TimerModel(store: store)
        var tab = Tab.timer
        #if DEBUG
        // Launch arguments used by CI screenshots, e.g. `-demo YES -tab drills`.
        if UserDefaults.standard.bool(forKey: "demo") {
            store.loadDemoData()
            timer.showDemo()
        }
        // `-autostart dryFire` or `-autostart live` runs a string straight away.
        if let mode = UserDefaults.standard.string(forKey: "autostart").flatMap(ShootingMode.init) {
            store.settings.mode = mode
            store.settings.startMode = .instant
            store.settings.parTime = 1
            timer.start()
        }
        tab = Tab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .timer
        #endif
        _store = State(initialValue: store)
        _timer = State(initialValue: timer)
        _tab = State(initialValue: tab)
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                TimerView().tabItem { Label("Timer", systemImage: "timer") }.tag(Tab.timer)
                DrillsView(startDrill: { drill in
                    timer.select(drill)
                    tab = .timer
                }).tabItem { Label("Drills", systemImage: "target") }.tag(Tab.drills)
                HistoryView().tabItem { Label("History", systemImage: "list.bullet") }.tag(Tab.history)
                SettingsView().tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
            }
            .environment(store)
            .environment(timer)
            .preferredColorScheme(store.settings.appearance.colorScheme)
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { timer.stop() }
            }
            .onChange(of: tab) { _, new in
                if new != .timer { timer.stop() }
            }
            .alert("Couldn't save", isPresented: Binding(get: { store.saveError != nil }, set: { if !$0 { store.saveError = nil } })) {
                Button("OK") {}
            } message: {
                Text(store.saveError ?? "")
            }
        }
    }
}

extension Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
