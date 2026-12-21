import Foundation
import TrackerCore

extension AppModel {
    /// Short label for a task's effective schedule ("Today", "Wed", "12 Jan", "3 days late").
    func scheduleLabel(for task: TaskItem) -> String {
        if service.isLate(task) {
            let n = service.daysLate(task)
            return n == 1 ? "1 day late" : "\(n) days late"
        }
        let s = service.effectiveSchedule(task)
        guard let anchor = s.anchor else { return s.kind == .someday ? "Someday" : "" }
        let date = anchor.startDate(in: calendar)
        switch s.kind {
        case .date:
            let diff = calendar.dateComponents(
                [.day], from: today.startDate(in: calendar), to: date).day ?? 0
            if diff == 0 { return "Today" }
            if (1..<7).contains(diff) { return format(date) { $0.weekday(.abbreviated) } }
            return format(date) { $0.day().month(.abbreviated) }
        case .week: return "This week"
        case .month: return format(date) { $0.month(.wide) }
        case .someday: return "Someday"
        case .none: return ""
        }
    }
}
