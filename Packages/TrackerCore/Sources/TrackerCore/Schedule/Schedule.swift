import Foundation

public enum ScheduleKind: String, Codable, Sendable, CaseIterable {
    case date, week, month, someday, none
}

public struct Schedule: Equatable, Hashable, Sendable {
    public let kind: ScheduleKind
    public let anchor: Day?

    private init(kind: ScheduleKind, anchor: Day?) {
        self.kind = kind
        self.anchor = anchor
    }

    public static func date(_ d: Day) -> Schedule {
        Schedule(kind: .date, anchor: d)
    }

    public static func week(containing d: Day, calendar: Calendar) -> Schedule {
        Schedule(kind: .week, anchor: calendar.startOfWeek(d))
    }

    public static func month(containing d: Day, calendar: Calendar) -> Schedule {
        Schedule(kind: .month, anchor: calendar.startOfMonth(d))
    }

    public static let someday = Schedule(kind: .someday, anchor: nil)
    public static let none = Schedule(kind: .none, anchor: nil)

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
