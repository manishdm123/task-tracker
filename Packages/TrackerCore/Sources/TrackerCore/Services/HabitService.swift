import Foundation
import SwiftData

@MainActor
public final class HabitService {
    private let context: ModelContext
    private let clock: Clock
    private let calendar: Calendar

    public init(context: ModelContext, clock: Clock, calendar: Calendar) {
        self.context = context
        self.clock = clock
        self.calendar = calendar
    }

    private func commit() throws {
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
    }

    private var today: Day { calendar.today(clock) }

    // MARK: Habits

    public func createHabit(name: String, icon: String, colorHex: String,
                            target: Int, period: HabitPeriod) throws -> Habit {
        let all = try context.fetch(FetchDescriptor<Habit>())
        let h = Habit()
        h.name = name
        h.icon = icon
        h.colorHex = colorHex
        h.period = period
        h.createdAt = clock.now
        h.sortOrder = (all.map(\.sortOrder).max() ?? -1) + 1
        h.targetChanges = [TargetChange(effectiveDayKey: today.key, target: max(1, target))]
        context.insert(h)
        try commit()
        return h
    }

    private func nextWindow(_ h: Habit) -> HabitPeriodWindow {
        let current = periodWindow(containing: today, period: h.period, calendar: calendar)
        return periodWindow(containing: current.last.adding(days: 1, calendar: calendar),
                            period: h.period, calendar: calendar)
    }

    /// The target the next period will use (the pending edit, if any).
    public func nextTarget(_ h: Habit) -> Int {
        target(for: nextWindow(h), changes: h.targetChanges)
    }

    /// Updates name, icon and colour, and (when given) the target, in one commit.
    public func updateHabit(_ h: Habit, name: String, icon: String, colorHex: String,
                            target: Int? = nil) throws {
        h.name = name
        h.icon = icon
        h.colorHex = colorHex
        if let target { applyTarget(h, target) }
        try commit()
    }

    /// A new target applies from the first day of the next period (spec 12.2:
    /// no action subtracts XP). Edits in the same period replace the pending one.
    public func setTarget(_ h: Habit, _ target: Int) throws {
        applyTarget(h, target)
        try commit()
    }

    private func applyTarget(_ h: Habit, _ newTarget: Int) {
        let next = nextWindow(h)
        var changes = h.targetChanges.filter { $0.effectiveDayKey != next.first.key }
        let t = max(1, newTarget)
        if target(for: next, changes: changes) != t {
            changes.append(TargetChange(effectiveDayKey: next.first.key, target: t))
        }
        h.targetChanges = changes
    }

    public func archive(_ h: Habit) throws {
        h.archived = true
        try commit()
    }

    public func pause(_ h: Habit) throws {
        var ranges = h.pauseRanges
        guard !ranges.contains(where: { $0.endKey == nil }) else { return }
        ranges.append(PauseRange(startKey: today.key, endKey: nil))
        h.pauseRanges = ranges
        try commit()
    }

    public func resume(_ h: Habit) throws {
        var ranges = h.pauseRanges
        guard let i = ranges.firstIndex(where: { $0.endKey == nil }) else { return }
        if ranges[i].startKey >= today.key {
            ranges.remove(at: i)
        } else {
            ranges[i].endKey = today.adding(days: -1, calendar: calendar).key
        }
        h.pauseRanges = ranges
        try commit()
    }

    public func habits(includeArchived: Bool = false) throws -> [Habit] {
        try context.fetch(FetchDescriptor<Habit>())
            .filter { includeArchived || !$0.archived }
            .sorted {
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.id.uuidString < $1.id.uuidString
            }
    }

    // MARK: Check-ins

    private func rows(_ h: Habit, on day: Day) -> [HabitDay] {
        (h.days ?? []).filter { $0.dayKey == day.key }
    }

    /// Keeps one row for the day holding the summed count. Deletes the rest.
    private func mergedRow(_ h: Habit, on day: Day) -> HabitDay? {
        let r = rows(h, on: day)
        guard let keeper = r.first else { return nil }
        if r.count > 1 {
            keeper.count = r.reduce(0) { $0 + $1.count }
            for dup in r.dropFirst() { context.delete(dup) }
        }
        return keeper
    }

    public func checkIn(_ h: Habit) throws {
        if let row = mergedRow(h, on: today) {
            row.count += 1
        } else {
            let row = HabitDay()
            row.dayKey = today.key
            row.count = 1
            context.insert(row)
            row.habit = h
        }
        try commit()
    }

    public func removeCheckIn(_ h: Habit) throws {
        guard let row = mergedRow(h, on: today) else { return }
        row.count -= 1
        if row.count <= 0 { context.delete(row) }
        try commit()
    }

    public func count(_ h: Habit, on day: Day) -> Int {
        rows(h, on: day).reduce(0) { $0 + $1.count }
    }

    public func isPaused(_ h: Habit, on day: Day) -> Bool {
        h.pauseRanges.contains { day.key >= $0.startKey && ($0.endKey.map { day.key <= $0 } ?? true) }
    }

    // MARK: Periods

    private func creationDay(_ h: Habit) -> Day { Day(h.createdAt, calendar: calendar) }

    /// Summed check-in count per day key, merging duplicate rows.
    private func dayCounts(_ h: Habit) -> [Int: Int] {
        var counts: [Int: Int] = [:]
        for row in h.days ?? [] { counts[row.dayKey, default: 0] += row.count }
        return counts
    }

    private func result(_ w: HabitPeriodWindow, counts: [Int: Int], changes: [TargetChange],
                        ranges: [PauseRange], start: Day) -> PeriodResult {
        let lo = max(w.first.key, start.key)
        let hi = w.last.key
        var total = 0
        var d = w.first
        while d <= w.last {
            total += counts[d.key, default: 0]
            d = d.adding(days: 1, calendar: calendar)
        }
        let paused = ranges.contains { $0.startKey <= hi && ($0.endKey.map { $0 >= lo } ?? true) }
        return PeriodResult(window: w, count: total, target: target(for: w, changes: changes), paused: paused)
    }

    public func currentResult(_ h: Habit) -> PeriodResult {
        let w = periodWindow(containing: today, period: h.period, calendar: calendar)
        return result(w, counts: dayCounts(h), changes: h.targetChanges, ranges: h.pauseRanges,
                      start: creationDay(h))
    }

    /// Oldest first, ending with the current period, not before the creation day.
    /// Callers that need several stats should load this once and reuse it.
    public func results(_ h: Habit, lastPeriods: Int) -> [PeriodResult] {
        let start = creationDay(h)
        let changes = h.targetChanges, ranges = h.pauseRanges
        let counts = dayCounts(h)
        var out: [PeriodResult] = []
        var w = periodWindow(containing: today, period: h.period, calendar: calendar)
        while out.count < lastPeriods && w.last >= start {
            out.append(result(w, counts: counts, changes: changes, ranges: ranges, start: start))
            let prev = w.first.adding(days: -1, calendar: calendar)
            w = periodWindow(containing: prev, period: h.period, calendar: calendar)
        }
        return out.reversed()
    }

    public func percentHit(_ h: Habit, lastPeriods: Int) -> Double {
        TrackerCore.percentHit(results(h, lastPeriods: lastPeriods))
    }

    public func totalXP(_ h: Habit) -> Int {
        results(h, lastPeriods: Int.max).reduce(0) { $0 + habitXP(for: $1) }
    }

    /// Day key to the XP this habit earned that day, over all periods.
    public func xpByDay(_ h: Habit) -> [Int: Int] {
        let counts = dayCounts(h)
        return results(h, lastPeriods: Int.max).reduce(into: [:]) { out, r in
            out.merge(habitXPByDay(result: r, counts: counts, calendar: calendar), uniquingKeysWith: +)
        }
    }

    public func checkedInHabitCount(on day: Day) throws -> Int {
        try context.fetch(FetchDescriptor<Habit>()).filter { count($0, on: day) > 0 }.count
    }
}
