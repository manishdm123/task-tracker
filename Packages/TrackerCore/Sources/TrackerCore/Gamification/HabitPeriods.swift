import Foundation

public struct HabitPeriodWindow: Hashable, Sendable {
    public let first: Day
    public let last: Day
    public init(first: Day, last: Day) {
        self.first = first
        self.last = last
    }
}

public func periodWindow(containing d: Day, period: HabitPeriod, calendar: Calendar) -> HabitPeriodWindow {
    switch period {
    case .day: return HabitPeriodWindow(first: d, last: d)
    case .week: return HabitPeriodWindow(first: calendar.startOfWeek(d), last: calendar.endOfWeek(d))
    case .month: return HabitPeriodWindow(first: calendar.startOfMonth(d), last: calendar.endOfMonth(d))
    }
}

public struct PeriodResult: Hashable, Sendable {
    public let window: HabitPeriodWindow
    public let count: Int
    public let target: Int
    public let paused: Bool
    public var filled: Bool { count >= target }
    public init(window: HabitPeriodWindow, count: Int, target: Int, paused: Bool) {
        self.window = window
        self.count = count
        self.target = target
        self.paused = paused
    }
}

/// Newest change effective on or before the window's first day. If none,
/// the oldest change. If no changes, 1. A target edit is written effective on the
/// first day of the next period, so a period never changes target once it starts.
public func target(for window: HabitPeriodWindow, changes: [TargetChange]) -> Int {
    if let newest = changes.filter({ $0.effectiveDayKey <= window.first.key })
        .max(by: { $0.effectiveDayKey < $1.effectiveDayKey }) {
        return newest.target
    }
    return changes.min(by: { $0.effectiveDayKey < $1.effectiveDayKey })?.target ?? 1
}

/// Check-ins past the target earn nothing.
public func habitXP(for r: PeriodResult) -> Int {
    XPRules.checkIn * min(r.count, r.target) + (r.filled ? XPRules.ringBonus : 0)
}

/// Longest run of filled periods. Paused periods neither break nor extend a run.
public func bestRun(_ results: [PeriodResult]) -> Int {
    var best = 0, run = 0
    for r in results where !r.paused {
        if r.filled {
            run += 1
            best = max(best, run)
        } else {
            run = 0
        }
    }
    return best
}

/// Share of non-paused periods that were filled; 0 when there are none.
public func percentHit(_ results: [PeriodResult]) -> Double {
    let live = results.filter { !$0.paused }
    guard !live.isEmpty else { return 0 }
    return Double(live.filter(\.filled).count) / Double(live.count)
}
