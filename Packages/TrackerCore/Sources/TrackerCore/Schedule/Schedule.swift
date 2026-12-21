import Foundation

public enum ScheduleKind: String, Codable, Sendable, CaseIterable {
    case date, week, month, someday, none
}

public struct Schedule: Equatable, Hashable, Sendable {
    public let kind: ScheduleKind
    public let anchor: Day?

    private init(raw kind: ScheduleKind, anchor: Day?) {
        self.kind = kind
        self.anchor = anchor
    }

    /// Rebuilds a schedule from a stored pair. Does not normalize the anchor
    /// (stored anchors are already a Monday or the 1st). Inconsistent pairs become `.none`.
    public init(kind: ScheduleKind, anchor: Day?) {
        switch (kind, anchor) {
        case (.date, .some), (.week, .some), (.month, .some), (.someday, nil), (.none, nil):
            self.init(raw: kind, anchor: anchor)
        default:
            self.init(raw: .none, anchor: nil)
        }
    }

    public static func date(_ d: Day) -> Schedule {
        Schedule(raw: .date, anchor: d)
    }

    public static func week(containing d: Day, calendar: Calendar) -> Schedule {
        Schedule(raw: .week, anchor: calendar.startOfWeek(d))
    }

    public static func month(containing d: Day, calendar: Calendar) -> Schedule {
        Schedule(raw: .month, anchor: calendar.startOfMonth(d))
    }

    public static let someday = Schedule(raw: .someday, anchor: nil)
    public static let none = Schedule(raw: .none, anchor: nil)

    public func firstDay(calendar: Calendar) -> Day? {
        switch kind {
        case .date, .week, .month: anchor
        case .someday, .none: nil
        }
    }

    public func lastDay(calendar: Calendar) -> Day? {
        guard let anchor else { return nil }
        switch kind {
        case .date: return anchor
        case .week: return calendar.endOfWeek(anchor)
        case .month: return calendar.endOfMonth(anchor)
        case .someday, .none: return nil
        }
    }

    public func isLate(today: Day, calendar: Calendar) -> Bool {
        guard let last = lastDay(calendar: calendar) else { return false }
        return last < today
    }

    public func daysLate(today: Day, calendar: Calendar) -> Int {
        guard isLate(today: today, calendar: calendar),
              let last = lastDay(calendar: calendar) else { return 0 }
        return calendar.dateComponents(
            [.day], from: last.startDate(in: calendar), to: today.startDate(in: calendar)
        ).day ?? 0
    }

    public static func effective(own: Schedule, parent: Schedule?) -> Schedule {
        if own.kind == .none, let parent { return parent }
        return own
    }
}
