import SwiftUI
import TrackerCore

struct TimeListView: View {
    @Environment(AppModel.self) private var model
    let view: TimeView
    @Binding var selectedTask: UUID?

    private var title: String {
        switch view {
        case .today: "Today"
        case .thisWeek: "This Week"
        case .thisMonth: "This Month"
        case .upcoming: "Upcoming"
        case .someday: "Someday"
        }
    }

    private var symbol: String {
        switch view {
        case .today: "sun.max.fill"
        case .thisWeek: "calendar"
        case .thisMonth: "calendar.badge.clock"
        case .upcoming: "calendar.badge.plus"
        case .someday: "archivebox"
        }
    }

    private var subtitle: String {
        switch view {
        case .today: Date().formatted(.dateTime.weekday(.wide).day().month(.wide))
        case .thisWeek: Date().formatted(.dateTime.month(.wide).year())
        case .thisMonth: Date().formatted(.dateTime.month(.wide).year())
        case .upcoming: "Beyond this month"
        case .someday: "No date yet"
        }
    }

    var body: some View {
        _ = model.revision
        let tasks = loadTasks()
        return ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: 24))
                        .foregroundStyle(Theme.color(for: view))
                    Text(title)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Theme.text)
                }
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 12)
                if tasks.isEmpty {
                    Text("Nothing here.")
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 20)
                }
                ForEach(tasks, id: \.id) { task in
                    TaskRow(task: task, isSelected: selectedTask == task.id)
                        .onTapGesture { selectedTask = task.id }
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.bg)
    }

    private func loadTasks() -> [TaskItem] {
        do { return try model.service.openTasks(in: view) } catch {
            model.lastError = String(describing: error)
            return []
        }
    }
}
