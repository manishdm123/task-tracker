import Foundation
import SwiftData

@MainActor
public final class GameService {
    private let context: ModelContext
    private let clock: Clock
    private let calendar: Calendar
    private let habits: HabitService

    public init(context: ModelContext, clock: Clock, calendar: Calendar, habits: HabitService) {
        self.context = context
        self.clock = clock
        self.calendar = calendar
        self.habits = habits
    }

    private func commit() throws {
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
    }

    private var today: Day { calendar.today(clock) }

    // MARK: Daily goal

    private func goalChanges() throws -> [(day: Day, goal: Int, createdAt: Date)] {
        try context.fetch(FetchDescriptor<GoalChange>()).compactMap { c in
            Day(key: c.effectiveDayKey).map { (day: $0, goal: c.goal, createdAt: c.createdAt) }
        }
    }

    public func dailyGoal(on d: Day) throws -> Int {
        goal(on: d, changes: try goalChanges())
    }

    /// Adds a change effective today, clamped to 1...10. Changes made today collapse to one row.
    public func setDailyGoal(_ g: Int) throws {
        let todays = try context.fetch(FetchDescriptor<GoalChange>())
            .filter { $0.effectiveDayKey == today.key }
            .sorted { $0.createdAt > $1.createdAt }
        let row: GoalChange
        if let keeper = todays.first {
            row = keeper
            for dup in todays.dropFirst() { context.delete(dup) }
        } else {
            row = GoalChange()
            row.effectiveDayKey = today.key
            context.insert(row)
        }
        row.goal = min(max(g, 1), 10)
        row.createdAt = clock.now
        try commit()
    }

    // MARK: Completions

    func completionDay(_ t: TaskItem) -> Day? {
        t.completedAt.map { Day($0, calendar: calendar) }
    }

    public func completions(on d: Day) throws -> Int {
        let tasks = try context.fetch(FetchDescriptor<TaskItem>())
            .filter { t in completionDay(t) == d }.count
        return tasks + (try habits.checkedInHabitCount(on: d))
    }

    public func isGoalMet(on d: Day) throws -> Bool {
        try completions(on: d) >= dailyGoal(on: d)
    }

    // MARK: Streak

    /// Day key to tasks completed plus habits checked in that day.
    public func completionCounts() throws -> [Int: Int] {
        try completionCounts(tasks: try context.fetch(FetchDescriptor<TaskItem>()))
    }

    /// `completionCounts` for tasks the caller already fetched (all of them).
    func completionCounts(tasks: [TaskItem]) throws -> [Int: Int] {
        var counts: [Int: Int] = [:]
        for t in tasks {
            if let d = completionDay(t) { counts[d.key, default: 0] += 1 }
        }
        // One habit counts once per day, whatever its check-in count.
        var perHabitDay: [Int: Set<UUID>] = [:]
        for hd in try context.fetch(FetchDescriptor<HabitDay>()) where hd.count > 0 {
            guard let hid = hd.habit?.id else { continue }
            perHabitDay[hd.dayKey, default: []].insert(hid)
        }
        for (key, set) in perHabitDay { counts[key, default: 0] += set.count }
        return counts
    }

    /// First active day and the met rule, from the stored data.
    private func goalHistory(counts: [Int: Int]) throws -> (first: Day?, met: (Day) -> Bool) {
        let changes = try goalChanges()
        let first = counts.filter { $0.value > 0 }.keys.min().flatMap { Day(key: $0) }
        return (first, { d in counts[d.key, default: 0] >= goal(on: d, changes: changes) })
    }

    public func streak() throws -> StreakResult {
        let history = try goalHistory(counts: try completionCounts())
        return TrackerCore.streak(
            today: today, firstActiveDay: history.first, met: history.met, calendar: calendar)
    }

    public func dayStatuses(from: Day, to: Day) throws -> [(day: Day, status: DayStatus)] {
        try dayStatuses(from: from, to: to, counts: try completionCounts())
    }

    /// `dayStatuses` from completion counts the caller already built.
    func dayStatuses(from: Day, to: Day, counts: [Int: Int]) throws -> [(day: Day, status: DayStatus)] {
        let history = try goalHistory(counts: counts)
        return TrackerCore.dayStatuses(
            from: from, to: to, today: today, firstActiveDay: history.first, met: history.met,
            calendar: calendar)
    }

    // MARK: XP

    public func totalXP() throws -> Int {
        let tasks = try context.fetch(FetchDescriptor<TaskItem>()).reduce(0) { $0 + $1.earnedXP }
        let projects = try context.fetch(FetchDescriptor<Project>()).reduce(0) { $0 + $1.earnedXP }
        let habitXP = try habits.habits(includeArchived: true).reduce(0) { $0 + habits.totalXP($1) }
        return tasks + projects + habitXP
    }

    public func levelProgress() throws -> LevelProgress {
        Levels.progress(forXP: try totalXP())
    }

    // MARK: Badges

    /// One entry per badge id. Duplicate rows merge to the earliest date.
    public func earnedBadges() throws -> [(BadgeID, Date)] {
        var earliest: [BadgeID: Date] = [:]
        for row in try context.fetch(FetchDescriptor<EarnedBadge>()) {
            guard let id = BadgeID(rawValue: row.badgeId) else { continue }
            if let d = earliest[id], d <= row.earnedAt { continue }
            earliest[id] = row.earnedAt
        }
        return BadgeID.allCases.compactMap { id in earliest[id].map { (id, $0) } }
    }

    private func badgeStats(earned: Set<BadgeID>) throws -> BadgeStats {
        let tasks = TaskService(context: context, clock: clock, calendar: calendar)
        let completedTasks = try context.fetch(FetchDescriptor<TaskItem>()).filter { $0.completedAt != nil }.count
        let done = try tasks.completedProjects()
        let completedProjects = done.count
        // Late open tasks in every non-archived project, completed ones included.
        let totalLate = try (tasks.projects() + done.filter { !$0.archived })
            .reduce(0) { $0 + tasks.lateCount(for: $1) }
        var anyRing = false, longest = 0
        for h in try habits.habits(includeArchived: true) {
            let results = habits.results(h, lastPeriods: Int.max)
            if results.contains(where: { $0.filled && !$0.paused }) { anyRing = true }
            longest = max(longest, bestRun(results))
        }
        return BadgeStats(
            completedTasks: completedTasks, completedProjects: completedProjects,
            currentStreak: try streak().length, totalLate: totalLate,
            anyRingFilled: anyRing, longestRingRun: longest, earned: earned)
    }

    /// Stores newly earned badges and removes duplicate rows.
    /// Returns the new badges that are not hidden.
    @discardableResult
    public func evaluateBadges() throws -> [BadgeID] {
        let rows = try context.fetch(FetchDescriptor<EarnedBadge>())
        var keepers: [String: EarnedBadge] = [:]
        for row in rows.sorted(by: { $0.earnedAt < $1.earnedAt }) {
            if keepers[row.badgeId] == nil { keepers[row.badgeId] = row } else { context.delete(row) }
        }
        let earned = Set(keepers.keys.compactMap(BadgeID.init(rawValue:)))
        let new = newlyEarned(try badgeStats(earned: earned))
        for id in new {
            let row = EarnedBadge()
            row.badgeId = id.rawValue
            row.earnedAt = clock.now
            context.insert(row)
        }
        try commit()
        return new.filter { !$0.isHidden }
    }
}
