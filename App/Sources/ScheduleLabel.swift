import Foundation
import TrackerCore

extension AppModel {
    /// Short label for a task's effective schedule ("Today", "Wed", "12 Jan", "3 days late").
    func scheduleLabel(for task: TaskItem) -> String {
        if service.isLate(task) {
            let n = service.daysLate(task)
            return n == 1 ? "1 day late" : "\(n) days late"
        }
        return text(for: scheduleLabelParts(service.effectiveSchedule(task), today: today, calendar: calendar))
    }

    /// Text for label parts. `named` adds "Tomorrow" and "This month" (used by the New Task chip).
    func text(for parts: ScheduleLabelParts, named: Bool = false) -> String {
        switch parts {
        case .none: return named ? "Same as parent" : ""
        case .someday: return "Someday"
        case .date(let day, let diff):
            if diff == 0 { return "Today" }
            if named && diff == 1 { return "Tomorrow" }
            let date = day.startDate(in: calendar)
            if (1..<7).contains(diff) { return format(date) { $0.weekday(.abbreviated) } }
            return format(date) { $0.day().month(.abbreviated) }
        case .thisWeek: return "This week"
        case .nextWeek: return "Next week"
        case .weekOf(let day):
            return "Week of " + format(day.startDate(in: calendar)) { $0.day().month(.abbreviated) }
        case .thisMonth:
            return named ? "This month" : format(today.startDate(in: calendar)) { $0.month(.wide) }
        case .month(let day): return format(day.startDate(in: calendar)) { $0.month(.wide) }
        }
    }
}
