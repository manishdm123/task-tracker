import Foundation

/// Goal in force on `d`: the newest change with day <= d. Ties on the same
/// day go to the newest `createdAt`. No change in force gives `defaultGoal`.
public func goal(on d: Day, changes: [(day: Day, goal: Int, createdAt: Date)], defaultGoal: Int = 3) -> Int {
    changes.filter { $0.day <= d }
        .max { a, b in a.day != b.day ? a.day < b.day : a.createdAt < b.createdAt }?
        .goal ?? defaultGoal
}

public struct StreakResult: Equatable, Sendable {
    public let length: Int
    /// Newest first.
    public let frozenDays: [Day]
    public let todayMet: Bool
    public init(length: Int, frozenDays: [Day], todayMet: Bool) {
        self.length = length
        self.frozenDays = frozenDays
        self.todayMet = todayMet
    }
}

public enum DayStatus: String, Sendable {
    /// `open` is today while not met. `inactive` is before the first active day, or after today.
    case met, frozen, missed, open, inactive
}

/// Walks back from today (or yesterday if today is not met). A met day adds 1.
/// A missed day spends its calendar week's single freeze, else the walk stops.
/// Frozen days add 0. The walk never goes before `firstActiveDay`.
/// An unmet today never spends a freeze and never breaks the streak.
/// `usedWeeks` holds the Monday keys of the weeks whose freeze is already spent.
public func streak(today: Day, firstActiveDay: Day?, met: (Day) -> Bool, calendar: Calendar,
                   usedWeeks: Set<Int> = []) -> StreakResult {
    let todayMet = met(today)
    guard let first = firstActiveDay else {
        return StreakResult(length: 0, frozenDays: [], todayMet: todayMet)
    }
    var cursor = todayMet ? today : today.adding(days: -1, calendar: calendar)
    var length = 0
    var frozen: [Day] = []
    var usedWeeks = usedWeeks
    var frozenAtLastMet = 0
    while cursor >= first {
        if met(cursor) {
            length += 1
            frozenAtLastMet = frozen.count
        } else {
            let week = calendar.startOfWeek(cursor).key
            guard !usedWeeks.contains(week) else { break }
            usedWeeks.insert(week)
            frozen.append(cursor)
        }
        cursor = cursor.adding(days: -1, calendar: calendar)
    }
    // A freeze with no met day before it protects nothing.
    frozen = Array(frozen.prefix(frozenAtLastMet))
    return StreakResult(length: length, frozenDays: frozen, todayMet: todayMet)
}

/// Status of each day in `from...to`, oldest first. Earlier streaks are walked
/// like the current one, newest first, so a week has one freeze in total.
/// The whole history is walked, so a day's status does not depend on the range.
public func dayStatuses(from: Day, to: Day, today: Day, firstActiveDay: Day?,
                        met: (Day) -> Bool, calendar: Calendar) -> [(day: Day, status: DayStatus)] {
    var frozen = Set<Day>()
    if let first = firstActiveDay {
        var usedWeeks = Set<Int>()
        var cursor: Day? = today
        while let end = cursor {
            let segment = streak(today: end, firstActiveDay: first, met: met, calendar: calendar,
                                 usedWeeks: usedWeeks)
            frozen.formUnion(segment.frozenDays)
            usedWeeks.formUnion(segment.frozenDays.map { calendar.startOfWeek($0).key })
            // Step to the day before the segment (before `end` if there is no segment).
            var previous = end.adding(days: -1, calendar: calendar)
            if segment.length > 0 {
                let start = segment.todayMet ? end : previous
                previous = start.adding(days: -(segment.length + segment.frozenDays.count), calendar: calendar)
            }
            while previous >= first && !met(previous) {
                previous = previous.adding(days: -1, calendar: calendar)
            }
            cursor = previous >= first ? previous : nil
        }
    }
    var result: [(day: Day, status: DayStatus)] = []
    var day = from
    while day <= to {
        let status: DayStatus
        if day > today || firstActiveDay.map({ day < $0 }) ?? true {
            status = .inactive
        } else if met(day) {
            status = .met
        } else if frozen.contains(day) {
            status = .frozen
        } else {
            status = day == today ? .open : .missed
        }
        result.append((day: day, status: status))
        day = day.adding(days: 1, calendar: calendar)
    }
    return result
}
