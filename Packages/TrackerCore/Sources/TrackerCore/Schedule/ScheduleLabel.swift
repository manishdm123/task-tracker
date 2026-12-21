import Foundation

/// What a schedule label says. The app turns date-bearing cases into text
/// with its own formatter; the week and month arithmetic lives here.
public enum ScheduleLabelParts: Equatable, Sendable {
    case none
    case someday
    /// A single day, with its distance from today (negative = past).
    case date(Day, daysFromToday: Int)
    case thisWeek
    case nextWeek
    /// A week other than this or next; the day is its Monday.
    case weekOf(Day)
    case thisMonth
    /// A month other than this one; the day is its first.
    case month(Day)
}

public func scheduleLabelParts(_ s: Schedule, today: Day, calendar: Calendar) -> ScheduleLabelParts {
    guard let anchor = s.anchor else { return s.kind == .someday ? .someday : .none }
    switch s.kind {
    case .date:
        let diff = calendar.dateComponents(
            [.day], from: today.startDate(in: calendar), to: anchor.startDate(in: calendar)).day ?? 0
        return .date(anchor, daysFromToday: diff)
    case .week:
        let thisWeek = calendar.startOfWeek(today)
        if anchor == thisWeek { return .thisWeek }
        if anchor == thisWeek.adding(days: 7, calendar: calendar) { return .nextWeek }
        return .weekOf(anchor)
    case .month:
        return anchor == calendar.startOfMonth(today) ? .thisMonth : .month(anchor)
    case .someday: return .someday
    case .none: return .none
    }
}
