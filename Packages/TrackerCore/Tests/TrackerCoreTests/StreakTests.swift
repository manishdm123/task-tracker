import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct StreakTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    func at(_ d: Int, _ h: Int = 10) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h))!
    }
    func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    func make(now: Date? = nil, ctx: ModelContext? = nil) throws
        -> (GameService, TaskService, HabitService, ModelContext) {
        let context = try ctx ?? ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let clock = FixedClock(now: now ?? at(21))
        let habits = HabitService(context: context, clock: clock, calendar: cal)
        let game = GameService(context: context, clock: clock, calendar: cal, habits: habits)
        let tasks = TaskService(context: context, clock: clock, calendar: cal)
        return (game, tasks, habits, context)
    }

    @discardableResult
    func done(_ ctx: ModelContext, on day: Int, count: Int = 1, xp: Int = 10, archived: Bool = false) -> [TaskItem] {
        (0..<count).map { i in
            let t = TaskItem()
            t.title = "t\(day)-\(i)"
            t.createdAt = at(day, 8)
            t.completedAt = at(day, 9 + i)
            t.earnedXP = xp
            t.archived = archived
            ctx.insert(t)
            return t
        }
    }

    @Test func goalPureFunction() {
        let ch: [(day: Day, goal: Int, createdAt: Date)] = [
            (d(10), 4, at(10, 8)), (d(10), 6, at(10, 9)), (d(15), 2, at(15, 8))]
        #expect(goal(on: d(9), changes: ch) == 3)
        #expect(goal(on: d(10), changes: ch) == 6)
        #expect(goal(on: d(20), changes: ch) == 2)
    }

    @Test func goalHistoryFreezesPast() throws {
        let ctx = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let (g0, _, _, _) = try make(now: at(20), ctx: ctx)
        done(ctx, on: 20, count: 3)
        try ctx.save()
        #expect(try g0.isGoalMet(on: d(20)))
        let (g1, _, _, _) = try make(now: at(21), ctx: ctx)
        try g1.setDailyGoal(5)
        #expect(try g1.isGoalMet(on: d(20)))
        #expect(try g1.dailyGoal(on: d(21)) == 5)
        #expect(try g1.dailyGoal(on: d(20)) == 3)
        try g1.setDailyGoal(4)
        let rows = try ctx.fetch(FetchDescriptor<GoalChange>())
        #expect(rows.count == 1)
        #expect(try g1.dailyGoal(on: d(21)) == 4)
    }

    @Test func dailyGoalClamps() throws {
        let (g, _, _, _) = try make()
        try g.setDailyGoal(0)
        #expect(try g.dailyGoal(on: d(21)) == 1)
        try g.setDailyGoal(50)
        #expect(try g.dailyGoal(on: d(21)) == 10)
    }

    @Test func habitCountsOncePerDay() throws {
        let (g, _, hs, ctx) = try make()
        let h = try hs.createHabit(name: "R", icon: "book", colorHex: "#fff", target: 3, period: .day)
        for _ in 0..<3 { try hs.checkIn(h) }
        done(ctx, on: 21)
        try ctx.save()
        #expect(try g.completions(on: d(21)) == 2)
    }

    /// Goal 1 so one completion meets a day.
    func setup(now: Int, met: [Int], ctx: ModelContext? = nil) throws -> GameService {
        let context = try ctx ?? ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let (g, _, _, _) = try make(now: at(now, 10), ctx: context)
        let gc = GoalChange()
        gc.effectiveDayKey = 20200101
        gc.goal = 1
        gc.createdAt = at(1)
        context.insert(gc)
        for m in met { done(context, on: m) }
        try context.save()
        return g
    }

    @Test func oneFreezePerWeek() throws {
        let g = try setup(now: 19, met: [14, 15, 16, 19])
        #expect(try g.streak().length == 1)
    }

    @Test func freezesInTwoWeeks() throws {
        let g = try setup(now: 17, met: [9, 10, 11, 12, 15, 16, 17])
        let r = try g.streak()
        #expect(r.length == 7)
        #expect(r.frozenDays == [d(14), d(13)])
    }

    @Test func todayNotMetKeepsStreak() throws {
        let g = try setup(now: 20, met: [17, 18, 19])
        let r = try g.streak()
        #expect(r.length == 3)
        #expect(!r.todayMet)
        #expect(r.frozenDays.isEmpty)
    }

    @Test func streakStopsAtFirstActivity() throws {
        let g = try setup(now: 20, met: [19, 20])
        #expect(try g.streak().length == 2)
    }

    @Test func noActivityIsZero() throws {
        let g = try setup(now: 20, met: [])
        #expect(try g.streak() == StreakResult(length: 0, frozenDays: [], todayMet: false))
    }

    @Test func uncompleteLowersToday() throws {
        let (g, tasks, _, _) = try make(now: at(21, 10))
        var ts: [TaskItem] = []
        for i in 0..<3 {
            ts.append(try tasks.createTask(title: "t\(i)", schedule: .date(d(21)), project: nil, parent: nil, firstNote: nil))
        }
        for t in ts { try tasks.complete(t) }
        #expect(try g.isGoalMet(on: d(21)))
        let xp = try g.totalXP()
        try tasks.uncomplete(ts[0])
        #expect(try !g.isGoalMet(on: d(21)))
        try tasks.complete(ts[0])
        #expect(try g.isGoalMet(on: d(21)))
        #expect(try g.totalXP() == xp)
    }

    @Test func totalXPSums() throws {
        let (g, tasks, hs, ctx) = try make()
        done(ctx, on: 21, xp: 10)
        done(ctx, on: 20, xp: 15, archived: true)
        let p = try tasks.createProject(name: "P", icon: "folder", colorHex: "#000")
        try tasks.completeProject(p, openTasks: .complete)
        let h = try hs.createHabit(name: "R", icon: "book", colorHex: "#fff", target: 1, period: .day)
        try hs.checkIn(h)
        try ctx.save()
        #expect(try g.totalXP() == 100)
        #expect(try g.levelProgress().level == 2)
    }
}
