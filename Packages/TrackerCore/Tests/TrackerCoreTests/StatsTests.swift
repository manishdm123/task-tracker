import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct StatsTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    func at(_ d: Int, month: Int = 12, hour: Int = 10) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: hour))!
    }
    func d(_ day: Int, month: Int = 12) -> Day { Day(year: 2026, month: month, day: day) }

    struct Services {
        let stats: StatsService
        let tasks: TaskService
        let habits: HabitService
        let game: GameService
    }

    func makeContext() throws -> ModelContext {
        ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
    }

    func make(_ context: ModelContext, now: Date) -> Services {
        let clock = FixedClock(now: now)
        let tasks = TaskService(context: context, clock: clock, calendar: cal)
        let habits = HabitService(context: context, clock: clock, calendar: cal)
        let game = GameService(context: context, clock: clock, calendar: cal, habits: habits)
        let stats = StatsService(context: context, clock: clock, calendar: cal,
                                 tasks: tasks, habits: habits, game: game)
        return Services(stats: stats, tasks: tasks, habits: habits, game: game)
    }

    @discardableResult
    func add(_ s: Services, _ schedule: Schedule, project: Project? = nil, parent: TaskItem? = nil) throws -> TaskItem {
        try s.tasks.createTask(title: "t", schedule: schedule, project: project, parent: parent, firstNote: nil)
    }

    /// Creates a task and completes it on the given date.
    @discardableResult
    func done(_ context: ModelContext, on date: Date) throws -> TaskItem {
        let s = make(context, now: date)
        let t = try add(s, .someday)
        try s.tasks.complete(t)
        return t
    }

    func habit(_ s: Services, target: Int, period: HabitPeriod) throws -> Habit {
        try s.habits.createHabit(name: "H", icon: "book", colorHex: "#fff", target: target, period: period)
    }

    // MARK: Habit XP by day

    @Test func habitXPByDaySplitsAcrossWeeks() throws {
        let ctx = try makeContext()
        let h = try habit(make(ctx, now: at(1)), target: 3, period: .month)
        for day in [4, 11, 18] { try make(ctx, now: at(day)).habits.checkIn(h) }
        let s = make(ctx, now: at(21))
        #expect(s.habits.xpByDay(h) == [20261204: 5, 20261211: 5, 20261218: 25])
    }

    @Test func habitXPByDayCaps() throws {
        let ctx = try makeContext()
        let s = make(ctx, now: at(21))
        let h = try habit(s, target: 2, period: .week)
        for _ in 0..<3 { try s.habits.checkIn(h) }
        #expect(s.habits.xpByDay(h) == [20261221: 30])
    }

    // MARK: Reports

    @Test func yearXPEqualsTotal() throws {
        let ctx = try makeContext()
        let s = make(ctx, now: at(21))
        let parent = try add(s, .date(d(21)))
        let child = try add(s, .none, parent: parent)
        let late = try add(s, .date(d(1)))
        for t in [child, parent, late] { try s.tasks.complete(t) }
        let p = try s.tasks.createProject(name: "P", icon: "folder", colorHex: "#000")
        try s.tasks.completeProject(p, openTasks: .complete)
        let h = try habit(s, target: 1, period: .week)
        try s.habits.checkIn(h)
        let report = try s.stats.report(.year)
        #expect(try s.game.totalXP() == 105)
        #expect(report.current.xp == 105)
        #expect(report.current.done == 3)
        #expect(report.current.rescued == 1)
        #expect(report.current.ringsFilled == 1)
    }

    @Test func plannedCountsWindowEnd() throws {
        let ctx = try makeContext()
        let s = make(ctx, now: at(21))
        let parent = try add(s, .date(d(23)))
        try add(s, .week(containing: d(21), calendar: cal))
        try add(s, .month(containing: d(21), calendar: cal))
        #expect(try s.stats.report(.week).current.planned == 2)
        #expect(try s.stats.report(.month).current.planned == 3)
        // A subtask without a date follows its parent. An open archived task is not planned.
        let child = try add(s, .none, parent: parent)
        #expect(try s.stats.report(.week).current.planned == 3)
        child.archived = true
        try ctx.save()
        #expect(try s.stats.report(.week).current.planned == 2)
    }

    /// Completions on Mon 14, Wed 16 and Fri 18.
    func lastWeek() throws -> ModelContext {
        let ctx = try makeContext()
        for day in [14, 16, 18] { try done(ctx, on: at(day)) }
        return ctx
    }

    @Test func previousUsesSameElapsedDays() throws {
        let s = make(try lastWeek(), now: at(23))
        let r = try s.stats.report(.week)
        #expect(r.previous.done == 2)
        #expect(r.previous.first == d(14))
        #expect(r.previous.last == d(16))
        #expect(r.previous.bars.map(\.count) == [1, 0, 1])
        #expect(r.current.first == d(21))
        #expect(r.current.last == d(27))
    }

    @Test func pastPeriodComparesWhole() throws {
        let ctx = try lastWeek()
        try done(ctx, on: at(9))
        let s = make(ctx, now: at(23))
        let r = try s.stats.report(.week, offset: -1)
        #expect(r.current.done == 3)
        #expect(r.previous.done == 1)
        #expect(r.previous.last == d(13))
    }

    @Test func positiveOffsetIsCurrent() throws {
        let s = make(try makeContext(), now: at(23))
        #expect(try s.stats.report(.week, offset: 2).current.first == d(21))
    }

    @Test func shortPreviousMonthIsWhole() throws {
        let s = make(try makeContext(), now: at(31, month: 3))
        let r = try s.stats.report(.month)
        #expect(r.previous.first == d(1, month: 2))
        #expect(r.previous.last == d(28, month: 2))
    }

    @Test func goalDaysAndFreezes() throws {
        let ctx = try makeContext()
        try make(ctx, now: at(1)).game.setDailyGoal(1)
        try done(ctx, on: at(22))
        try done(ctx, on: at(24))
        let r = try make(ctx, now: at(25)).stats.report(.week).current
        // The 21st is before the first active day and today (25th) is not met yet.
        #expect(r.goalDaysElapsed == 3)
        #expect(r.goalDaysMet == 2)
        #expect(r.freezesUsed == 1)
        #expect(r.bars.map(\.status) == [.inactive, .met, .frozen, .met, .open, .inactive, .inactive])
    }

    @Test func ringsCountByLastDayAndCurrentOnce() throws {
        let ctx = try makeContext()
        let early = make(ctx, now: at(14))
        let weekly = try habit(early, target: 1, period: .week)
        let monthly = try habit(early, target: 1, period: .month)
        try early.habits.checkIn(weekly)
        try early.habits.checkIn(monthly)
        let s = make(ctx, now: at(27))
        try s.habits.checkIn(weekly)
        try s.habits.archive(weekly)
        // This week: the weekly ring ending today (once) and the filled current month.
        #expect(try s.stats.report(.week).current.ringsFilled == 2)
        // Last week: only the weekly ring that ended in it.
        #expect(try s.stats.report(.week, offset: -1).current.ringsFilled == 1)
    }

    @Test func archivedCompletedStillCounts() throws {
        let ctx = try makeContext()
        let s = make(ctx, now: at(21))
        let t = try add(s, .date(d(21)))
        try s.tasks.complete(t)
        let before = try s.stats.report(.week).current
        #expect(try s.stats.overviewNow().cards[0].doneCount == 1)
        try s.tasks.delete(t)
        let after = try s.stats.report(.week).current
        #expect(after.done == before.done)
        #expect(after.xp == before.xp)
        #expect(after.planned == 1)
        #expect(try s.stats.overviewNow().cards[0].doneCount == 0)
    }

    @Test func emptyStore() throws {
        let s = make(try makeContext(), now: at(21))
        let r = try s.stats.report(.week).current
        #expect([r.done, r.planned, r.xp, r.goalDaysMet, r.goalDaysElapsed,
                 r.freezesUsed, r.rescued, r.ringsFilled] == Array(repeating: 0, count: 8))
        #expect(r.bars.count == 7)
        #expect(r.bars.allSatisfy { $0.count == 0 })
    }

    @Test func yearBarsAreClipped() throws {
        let ctx = try makeContext()
        try done(ctx, on: at(2, month: 1))
        let s = make(ctx, now: at(21))
        let bars = try s.stats.report(.year).current.bars
        // 2026 starts on a Thursday and ends on a Thursday.
        #expect(bars.first?.first == d(1, month: 1))
        #expect(bars.first?.last == d(4, month: 1))
        #expect(bars.first?.count == 1)
        #expect(bars.last?.first == d(28))
        #expect(bars.last?.last == d(31))
        #expect(bars.count == 53)
        #expect(bars.allSatisfy { $0.status == nil })
    }

    // MARK: Weekly summary

    @Test func weeklySummaryRule() {
        func show(_ dismissed: Int?, _ completions: Int) -> Bool {
            shouldShowWeeklySummary(thisWeek: 20261221, lastDismissedWeek: dismissed,
                                    lastWeekCompletions: completions)
        }
        #expect(show(nil, 4))
        #expect(!show(20261221, 4))
        #expect(show(20261214, 4))
        #expect(!show(nil, 0))
    }

    // MARK: Overview

    @Test func overviewCards() throws {
        let ctx = try makeContext()
        let s = make(ctx, now: at(21))
        let p = try s.tasks.createProject(name: "P", icon: "folder", colorHex: "#000")
        let due = try add(s, .date(d(21)))
        try add(s, .date(d(1)), project: p)
        let now = try s.stats.overviewNow()
        #expect(now.cards.map(\.view) == [.today, .thisWeek, .thisMonth])
        for card in now.cards { #expect(card.open.map(\.id) == [due.id]) }
        #expect(now.lateByProject.map(\.late) == [0, 1])
        #expect(now.lateByProject.last?.project.id == p.id)
    }
}
