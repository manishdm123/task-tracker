import SwiftUI
import TrackerCore

struct TimeListView: View {
    @Environment(AppModel.self) private var model
    let view: TimeView
    @Binding var selectedTask: UUID?
    @State private var tasks: [TaskItem] = []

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
        let todayDate = model.today.startDate(in: model.calendar)
        switch view {
        case .today:
            return model.format(todayDate) { $0.weekday(.wide).day().month(.wide) }
        case .thisWeek:
            let start = model.calendar.startOfWeek(model.today)
            let end = model.calendar.endOfWeek(model.today)
            let s = start.startDate(in: model.calendar), e = end.startDate(in: model.calendar)
            let startText = start.month == end.month
                ? model.format(s) { $0.day() }
                : model.format(s) { $0.day().month(.wide) }
            return "\(startText) – \(model.format(e) { $0.day().month(.wide) })"
        case .thisMonth: return model.format(todayDate) { $0.month(.wide).year() }
        case .upcoming: return "Beyond this month"
        case .someday: return "No date yet"
        }
    }

    var body: some View {
        ScrollView {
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
                    TaskRow(task: task, isSelected: selectedTask == task.id,
                            onDeleted: { clearSelection(ifDeleting: task) })
                        .onTapGesture { selectedTask = task.id }
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentMargins(.bottom, 86, for: .scrollContent)
        .background(Theme.bg)
        .task(id: LoadKey(view: view, revision: model.revision)) { load() }
    }

    private struct LoadKey: Hashable { let view: TimeView; let revision: Int }

    private func clearSelection(ifDeleting task: TaskItem) {
        let id = task.id
        if selectedTask == id { selectedTask = nil }
        tasks.removeAll { $0.id == id }
    }

    private func load() {
        do { tasks = try model.service.openTasks(in: view) } catch {
            model.lastError = String(describing: error)
        }
    }
}
