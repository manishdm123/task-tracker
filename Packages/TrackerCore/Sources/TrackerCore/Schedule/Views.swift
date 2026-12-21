import Foundation

public enum TimeView: String, CaseIterable, Sendable {
    case today, thisWeek, thisMonth, upcoming, someday
}

public func belongs(_ s: Schedule, to view: TimeView, today: Day, calendar: Calendar) -> Bool {
    if s.isLate(today: today, calendar: calendar) { return false }
    switch view {
    case .someday:
        return s.kind == .someday
    case .today:
        return s.kind == .date && s.anchor == today
    case .thisWeek:
        guard let anchor = s.anchor else { return false }
        let weekStart = calendar.startOfWeek(today)
        switch s.kind {
        case .date: return anchor >= weekStart && anchor <= calendar.endOfWeek(today)
        case .week: return anchor == weekStart
        default: return false
        }
    case .thisMonth:
        guard let first = s.firstDay(calendar: calendar),
              let last = s.lastDay(calendar: calendar) else { return false }
        switch s.kind {
        case .date, .week, .month:
            return first <= calendar.endOfMonth(today) && last >= calendar.startOfMonth(today)
        default: return false
        }
    case .upcoming:
        guard let first = s.firstDay(calendar: calendar) else { return false }
        return first > calendar.endOfMonth(today)
    }
}

public enum ProjectSection: Int, CaseIterable, Sendable {
    case late, today, thisWeek, thisMonth, later, noDate, someday
}

public func projectSection(for s: Schedule, today: Day, calendar: Calendar) -> ProjectSection {
    if s.isLate(today: today, calendar: calendar) { return .late }
    for (view, section) in [(TimeView.today, ProjectSection.today),
                            (.thisWeek, .thisWeek), (.thisMonth, .thisMonth)]
    where belongs(s, to: view, today: today, calendar: calendar) {
        return section
    }
    if belongs(s, to: .upcoming, today: today, calendar: calendar) { return .later }
    return s.kind == .someday ? .someday : .noDate
}
