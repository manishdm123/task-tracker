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

/// Walks back from today (or yesterday if today is not met). A met day adds 1.
/// A missed day spends its calendar week's single freeze, else the walk stops.
/// Frozen days add 0. The walk never goes before `firstActiveDay`.
/// An unmet today never spends a freeze and never breaks the streak.
public func streak(today: Day, firstActiveDay: Day?, met: (Day) -> Bool, calendar: Calendar) -> StreakResult {
    let todayMet = met(today)
    guard let first = firstActiveDay else {
        return StreakResult(length: 0, frozenDays: [], todayMet: todayMet)
    }
    var cursor = todayMet ? today : today.adding(days: -1, calendar: calendar)
    var length = 0
    var frozen: [Day] = []
    var usedWeeks = Set<Int>()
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
