import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct BadgeTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)
    func at(_ d: Int, _ h: Int = 10) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h))!
    }
    func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    func make() throws -> (GameService, TaskService, HabitService, ModelContext) {
        let context = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let clock = FixedClock(now: at(21))
        let habits = HabitService(context: context, clock: clock, calendar: cal)
        let game = GameService(context: context, clock: clock, calendar: cal, habits: habits)
        let tasks = TaskService(context: context, clock: clock, calendar: cal)
        return (game, tasks, habits, context)
    }

    @Test func thresholds() {
        #expect(newlyEarned(BadgeStats(completedTasks: 1)) == [.firstTask])
        #expect(newlyEarned(BadgeStats(completedTasks: 100, earned: [.firstTask])) == [.tasks100])
        #expect(newlyEarned(BadgeStats(currentStreak: 7)).contains(.streak7))
    }

    @Test func zeroLateNeedsPrecondition() {
        #expect(!newlyEarned(BadgeStats(totalLate: 0)).contains(.zeroLate))
        #expect(newlyEarned(BadgeStats(totalLate: 5)).contains(.late5Seen))
        #expect(newlyEarned(BadgeStats(totalLate: 0, earned: [.late5Seen])) == [.zeroLate])
    }

    @Test func badgesNeverRemoved() throws {
        let (game, tasks, _, _) = try make()
        let g = try tasks.ensureDefaultProject()
        let t = try tasks.createTask(title: "a", schedule: .someday, project: g, parent: nil, firstNote: nil)
        try tasks.complete(t)
        #expect(try game.evaluateBadges() == [.firstTask])
        try tasks.uncomplete(t)
        _ = try game.evaluateBadges()
        #expect(try game.earnedBadges().map(\.0).contains(.firstTask))
    }

    @Test func duplicateBadgesMerge() throws {
        let (game, _, _, ctx) = try make()
        for day in [15, 10] {
            let b = EarnedBadge()
            b.badgeId = BadgeID.firstTask.rawValue
            b.earnedAt = at(day)
            ctx.insert(b)
        }
        try ctx.save()
        let list = try game.earnedBadges()
        #expect(list.count == 1)
        #expect(list[0].1 == at(10))
        _ = try game.evaluateBadges()
        let rows = try ctx.fetch(FetchDescriptor<EarnedBadge>())
        #expect(rows.count == 1)
        #expect(rows[0].earnedAt == at(10))
    }

    @Test func lateInCompletedProjectCounts() throws {
        let (game, tasks, _, _) = try make()
        let p = try tasks.createProject(name: "P", icon: "folder", colorHex: "#fff")
        let late = try (0..<5).map {
            try tasks.createTask(title: "l\($0)", schedule: .date(d(20)), project: p, parent: nil, firstNote: nil)
        }
        try tasks.completeProject(p, openTasks: .complete)
        for t in late { try tasks.uncomplete(t) }
        _ = try game.evaluateBadges()
        #expect(try game.earnedBadges().map(\.0).contains(.late5Seen))
    }

    @Test func hiddenBadgeNotReturned() throws {
        let (game, tasks, _, _) = try make()
        let g = try tasks.ensureDefaultProject()
        for i in 0..<5 {
            _ = try tasks.createTask(title: "l\(i)", schedule: .date(d(20)), project: g, parent: nil, firstNote: nil)
        }
        #expect(try game.evaluateBadges() == [])
        #expect(try game.earnedBadges().map(\.0) == [.late5Seen])
    }

    @Test func ringBadges() throws {
        let (game, _, habits, ctx) = try make()
        let h = try habits.createHabit(name: "Run", icon: "figure.run", colorHex: "#fff", target: 1, period: .week)
        h.createdAt = at(1)
        for day in [1, 8, 15, 21] {  // four different weeks
            let hd = HabitDay()
            hd.habit = h
            hd.dayKey = d(day).key
            hd.count = 1
            ctx.insert(hd)
        }
        try ctx.save()
        let new = try game.evaluateBadges()
        #expect(new.contains(.firstRing))
        #expect(new.contains(.ringRun4))
    }

    @Test func catalogueHidesHidden() {
        #expect(!BadgeInfo.catalogue.contains { $0.id.isHidden })
        #expect(BadgeInfo.catalogue.count == BadgeID.allCases.count - 1)
    }
}
