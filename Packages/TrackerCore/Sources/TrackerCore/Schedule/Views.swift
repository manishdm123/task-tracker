import Foundation

public enum TimeView: String, CaseIterable, Sendable {
    case today, thisWeek, thisMonth, upcoming, someday

    /// The schedule a task gets when it is dropped on this view; nil when it takes no drops.
    public func dropSchedule(today: Day, calendar: Calendar) -> Schedule? {
        switch self {
        case .today: .date(today)
        case .thisWeek: .week(containing: today, calendar: calendar)
        case .thisMonth: .month(containing: today, calendar: calendar)
        case .upcoming: nil
        case .someday: .someday
        }
    }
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
    case late, today, thisWeek, thisMonth, later, someday
}

public func projectSection(for s: Schedule, today: Day, calendar: Calendar) -> ProjectSection {
    if s.isLate(today: today, calendar: calendar) { return .late }
    for (view, section) in [(TimeView.today, ProjectSection.today),
                            (.thisWeek, .thisWeek), (.thisMonth, .thisMonth)]
    where belongs(s, to: view, today: today, calendar: calendar) {
        return section
    }
    if belongs(s, to: .upcoming, today: today, calendar: calendar) { return .later }
    return .someday
}

/// A heading of the Upcoming timeline. Weeks sort before months, each oldest first.
public enum UpcomingGroup: Hashable, Sendable, Comparable {
    /// The Monday of the week.
    case week(Day)
    /// The 1st of the month.
    case month(Day)

    public static func < (lhs: UpcomingGroup, rhs: UpcomingGroup) -> Bool {
        switch (lhs, rhs) {
        case let (.week(a), .week(b)), let (.month(a), .month(b)): a < b
        case (.week, .month): true
        case (.month, .week): false
        }
    }
}

/// The timeline group of a schedule, or nil when it is not in Upcoming. Dates and weeks in the
/// current week (a date past the month end) or the 4 weeks after it group by week; everything
/// else groups by month.
public func upcomingGroup(for s: Schedule, today: Day, calendar: Calendar) -> UpcomingGroup? {
    guard belongs(s, to: .upcoming, today: today, calendar: calendar),
          let first = s.firstDay(calendar: calendar) else { return nil }
    if s.kind != .month {
        let current = calendar.startOfWeek(today)
        let week = calendar.startOfWeek(first)
        if week >= current && week <= current.adding(days: 28, calendar: calendar) { return .week(week) }
    }
    return .month(calendar.startOfMonth(first))
}

/// Groups items into timeline order; items keep their order within a group.
public func upcomingSections<Item>(_ items: [Item],
                                   group: (Item) -> UpcomingGroup?) -> [(UpcomingGroup, [Item])] {
    var groups: [UpcomingGroup: [Item]] = [:]
    for item in items {
        if let key = group(item) { groups[key, default: []].append(item) }
    }
    return groups.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
}
