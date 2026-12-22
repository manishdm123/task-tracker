import SwiftUI
import SwiftData
import TrackerCore

@main
struct TaskTrackerApp: App {
    private let container: ModelContainer?
    private let model: AppModel?
    private let startupError: String?

    init() {
        let raw = Bundle.main.object(forInfoDictionaryKey: "TrackerCloudKitContainer") as? String
        let id = (raw?.isEmpty == false) ? raw : nil
        do {
            let container = try TrackerStore.makeContainer(inMemory: false, cloudKitContainerID: id)
            let calendar = TrackerCalendar.make()
            let clock = SystemClock()
            let service = TaskService(context: container.mainContext, clock: clock, calendar: calendar)
            try service.ensureDefaultProject()
            try service.normalizeNoDate()
            _ = try service.backfillEarnedXP()
            let habits = HabitService(context: container.mainContext, clock: clock, calendar: calendar)
            let game = GameService(context: container.mainContext, clock: clock, calendar: calendar, habits: habits)
            let stats = StatsService(context: container.mainContext, clock: clock, calendar: calendar,
                                     tasks: service, habits: habits, game: game)
            self.container = container
            self.model = AppModel(service: service, habits: habits, game: game, stats: stats,
                                  calendar: calendar, clock: clock)
            self.startupError = nil
        } catch {
            self.container = nil
            self.model = nil
            self.startupError = String(describing: error)
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container, let model {
                RootView()
                    .environment(model)
                    .modelContainer(container)
            } else {
                Text("Could not open the task store: \(startupError ?? "unknown error")")
                    .padding(40)
            }
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            if let model {
                CommandGroup(replacing: .newItem) {
                    Button("New Task") { model.showNewTask = true }
                        .keyboardShortcut("n", modifiers: .command)
                }
            }
            #if DEBUG
            if let model, let container {
                CommandMenu("Debug") {
                    Button("Load sample data") {
                        model.perform { try SampleData.load(model: model, context: container.mainContext) }
                    }
                }
            }
            #endif
        }
        Settings {
            if let model {
                SettingsView().environment(model)
            }
        }
    }
}
