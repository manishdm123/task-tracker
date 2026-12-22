import SwiftUI
import TrackerCore

struct TimeListView: View {
    @Environment(AppModel.self) private var model
    let view: TimeView
    @Binding var selection: TaskSelection
    /// In drawn order.
    @State private var tasks: [TaskItem] = []
    /// The timeline group of each task; empty outside Upcoming.
    @State private var groups: [UUID: UpcomingGroup] = [:]
    /// The view `tasks` was loaded for; held rows carry over only within the same view.
    @State private var loadedView: TimeView?
    @FocusState private var listFocused: Bool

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
            return model.formatRange(model.calendar.startOfWeek(model.today),
                                     model.calendar.endOfWeek(model.today))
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
                if view == .today {
                    WeeklySummaryCard()
                        .padding(.bottom, 6)
                }
                if tasks.isEmpty {
                    Text(view == .someday ? "Nothing parked here." : "Nothing here.")
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 20)
                }
                if view == .upcoming {
                    timeline
                } else {
                    ForEach(tasks, id: \.id) { row($0) }
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentMargins(.bottom, 86, for: .scrollContent)
        .multiSelect($selection, order: visibleIDs, focus: $listFocused, onDeleted: prune)
        .background(Theme.bg)
        .task(id: LoadKey(view: view, revision: model.revision)) { load() }
    }

    private func row(_ task: TaskItem) -> some View {
        TaskRow(task: task, isSelected: selection.ids.contains(task.id),
                selected: model.selectedTasks(with: task.id, selection: selection, order: visibleIDs),
                onDeleted: prune)
            .onTapGesture {
                handleTap(task.id, order: visibleIDs(), selection: &selection)
                listFocused = true
            }
    }

    /// The tasks a multi-selection can hold; held completed rows are left out.
    private func visibleIDs() -> [UUID] { openIDs(tasks) }

    private func openIDs(_ rows: [TaskItem]) -> [UUID] {
        rows.filter { !$0.isGone && !$0.isCompleted }.map(\.id)
    }

    /// Built from `tasks`, so a pruned task leaves its group and an empty group disappears.
    private var timeline: some View {
        let sections = upcomingSections(tasks) { groups[$0.id] }
        let color = Theme.color(for: .upcoming)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(sections, id: \.0) { group, rows in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(color)
                            .frame(width: 9, height: 9)
                        Text(header(for: group))
                            .font(.headline)
                            .foregroundStyle(Theme.text)
                    }
                    ForEach(rows, id: \.id) { row($0).padding(.leading, 19) }
                }
                .padding(.bottom, 16)
                .background(alignment: .leading) {
                    // The line starts at the first dot and runs through the later groups.
                    Rectangle()
                        .fill(color.opacity(0.35))
                        .frame(width: 1)
                        .padding(.top, group == sections.first?.0 ? 8 : 0)
                        .padding(.leading, 4)
                }
            }
        }
    }

    private func header(for group: UpcomingGroup) -> String {
        switch group {
        case .week(let monday):
            let sunday = model.calendar.endOfWeek(monday)
            let text = { (day: Day) in
                model.format(day.startDate(in: model.calendar)) { $0.day().month(.abbreviated) }
            }
            return "\(text(monday)) – \(text(sunday))"
        case .month(let first):
            let date = first.startDate(in: model.calendar)
            return first.year == model.today.year
                ? model.format(date) { $0.month(.wide) }
                : model.format(date) { $0.month(.wide).year() }
        }
    }

    private struct LoadKey: Hashable { let view: TimeView; let revision: Int }

    /// Drops the deleted tasks (and their subtasks) before the delete, so no view reads them.
    private func prune(_ ids: Set<UUID>) {
        selection.remove(ids)
        tasks.removeAll { ids.contains($0.id) }
    }

    private func load() {
        do {
            let old = loadedView == view ? tasks : []
            let new: [TaskItem]
            var newGroups: [UUID: UpcomingGroup] = [:]
            if view == .upcoming {
                let timeline = try model.service.upcomingTimeline()
                for (group, rows) in timeline {
                    for task in rows { newGroups[task.id] = group }
                }
                new = timeline.flatMap(\.1)
            } else {
                new = try model.service.openTasks(in: view)
            }
            var next = keepingRecentlyCompleted(old: old, new: new, held: model.recentlyCompleted)
            if view == .upcoming {
                // A held row keeps the group it had.
                for task in next where newGroups[task.id] == nil { newGroups[task.id] = groups[task.id] }
                next = upcomingSections(next) { newGroups[$0.id] }.flatMap(\.1)
            }
            loadedView = view
            withAnimation(completedRowsLeave(old: old, new: next) ? .easeInOut(duration: 0.35) : nil) {
                tasks = next
                groups = newGroups
            }
            selection.listReloaded(visible: openIDs(next))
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
