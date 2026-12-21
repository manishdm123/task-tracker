import SwiftUI
import TrackerCore

struct TimeListView: View {
    @Environment(AppModel.self) private var model
    let view: TimeView
    @Binding var selectedTask: UUID?
    @State private var tasks: [TaskItem] = []
    /// The view `tasks` was loaded for; held rows carry over only within the same view.
    @State private var loadedView: TimeView?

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
        case .someday: return "Parked for later"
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
                    Text(view == .someday ? "Nothing parked here." : "Nothing here.")
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 20)
                }
                ForEach(tasks, id: \.id) { task in
                    TaskRow(task: task, isSelected: selectedTask == task.id,
                            onDeleted: { prune($0) })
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

    /// Drops the deleted tasks (and their subtasks) before the delete, so no view reads them.
    private func prune(_ ids: Set<UUID>) {
        if let selectedTask, ids.contains(selectedTask) { self.selectedTask = nil }
        tasks.removeAll { ids.contains($0.id) }
    }

    private func load() {
        do {
            let old = loadedView == view ? tasks : []
            let next = keepingRecentlyCompleted(old: old, new: try model.service.openTasks(in: view),
                                                held: model.recentlyCompleted)
            loadedView = view
            withAnimation(completedRowsLeave(old: old, new: next) ? .easeInOut(duration: 0.35) : nil) {
                tasks = next
            }
        } catch {
            model.lastError = String(describing: error)
        }
    }
}

/// Keeps rows completed in the last ~1 s at their old positions, so a checked-off task
/// stays in place (as completed) until the delayed reload moves it (spec 13, step 6).
@MainActor
func keepingRecentlyCompleted(old: [TaskItem], new: [TaskItem], held: Set<UUID>) -> [TaskItem] {
    guard !held.isEmpty else { return new }
    var result = new
    let present = Set(new.map(\.id))
    for (index, task) in old.enumerated()
    where held.contains(task.id) && !present.contains(task.id) && !task.isGone && !task.archived {
        result.insert(task, at: min(index, result.count))
    }
    return result
}

/// True when a completed row leaves the list, so the reload animates it out.
@MainActor
func completedRowsLeave(old: [TaskItem], new: [TaskItem]) -> Bool {
    let ids = Set(new.map(\.id))
    return old.contains { !$0.isGone && $0.isCompleted && !ids.contains($0.id) }
}
