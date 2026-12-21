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

    /// Adds a change effective today. Changes made today collapse to one row.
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
        row.goal = g
        row.createdAt = clock.now
        try commit()
    }

    // MARK: Completions

    private func completionDay(_ t: TaskItem) -> Day? {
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

    public func streak() throws -> StreakResult {
        var counts: [Int: Int] = [:]
        for t in try context.fetch(FetchDescriptor<TaskItem>()) {
            if let d = completionDay(t) { counts[d.key, default: 0] += 1 }
        }
        // One habit counts once per day, whatever its check-in count.
        var perHabitDay: [Int: Set<UUID>] = [:]
        for hd in try context.fetch(FetchDescriptor<HabitDay>()) where hd.count > 0 {
            guard let hid = hd.habit?.id else { continue }
            perHabitDay[hd.dayKey, default: []].insert(hid)
        }
        for (key, set) in perHabitDay { counts[key, default: 0] += set.count }

        let changes = try goalChanges()
        let first = counts.filter { $0.value > 0 }.keys.min().flatMap { Day(key: $0) }
        return TrackerCore.streak(
            today: today, firstActiveDay: first,
            met: { d in counts[d.key, default: 0] >= goal(on: d, changes: changes) },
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
}
