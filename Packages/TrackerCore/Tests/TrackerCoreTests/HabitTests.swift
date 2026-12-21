import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct HabitTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    func at(_ d: Int, _ h: Int = 10, month: Int = 12, year: Int = 2026) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: d, hour: h))!
    }
    func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    func makeService(now: Date? = nil, ctx: ModelContext? = nil) throws -> (HabitService, ModelContext) {
        let context = try ctx ?? ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        return (HabitService(context: context, clock: FixedClock(now: now ?? at(21)), calendar: cal), context)
    }

    @Test func periodWindows() {
        let day = periodWindow(containing: d(21), period: .day, calendar: cal)
        #expect(day.first == d(21) && day.last == d(21))
        let wk = periodWindow(containing: d(30), period: .week, calendar: cal)
        #expect(wk.first == d(28))
        #expect(wk.last == Day(year: 2027, month: 1, day: 3))
        let mo = periodWindow(containing: Day(year: 2027, month: 2, day: 15), period: .month, calendar: cal)
        #expect(mo.first == Day(year: 2027, month: 2, day: 1))
        #expect(mo.last == Day(year: 2027, month: 2, day: 28))
    }

    @Test func checkInCapsXP() throws {
        let (svc, _) = try makeService()
        let h = try svc.createHabit(name: "Run", icon: "figure.run", colorHex: "#fff", target: 3, period: .week)
        for _ in 0..<4 { try svc.checkIn(h) }
        let r = svc.currentResult(h)
        #expect(r.count == 4)
        #expect(habitXP(for: r) == 35)
    }

    @Test func duplicateRowsMerge() throws {
        let (svc, ctx) = try makeService()
        let h = try svc.createHabit(name: "Read", icon: "book", colorHex: "#fff", target: 1, period: .day)
        for _ in 0..<2 {
            let row = HabitDay()
            row.dayKey = d(21).key
            row.count = 1
            ctx.insert(row)
            row.habit = h
        }
        try ctx.save()
        #expect(svc.count(h, on: d(21)) == 2)
        #expect(habitXP(for: svc.currentResult(h)) == 25)
        try svc.checkIn(h)
        #expect((h.days ?? []).count == 1)
        #expect(svc.count(h, on: d(21)) == 3)
    }

    @Test func removeCheckInFloorsAtZero() throws {
        let (svc, _) = try makeService()
        let h = try svc.createHabit(name: "Read", icon: "book", colorHex: "#fff", target: 1, period: .day)
        try svc.checkIn(h)
        try svc.removeCheckIn(h)
        try svc.removeCheckIn(h)
        #expect(svc.count(h, on: d(21)) == 0)
        #expect((h.days ?? []).isEmpty)
    }

    @Test func targetChangeFreezesPast() throws {
        let (early, ctx) = try makeService(now: at(1))
        let h = try early.createHabit(name: "Gym", icon: "dumbbell", colorHex: "#fff", target: 2, period: .week)
        let (wk, _) = try makeService(now: at(8), ctx: ctx)
        try wk.checkIn(h)
        try wk.checkIn(h)
        let (now, _) = try makeService(ctx: ctx)
        try now.setTarget(h, 4)
        let rs = now.results(h, lastPeriods: 12)
        let w7 = rs.first { $0.window.first == d(7) }!
        #expect(w7.target == 2 && w7.filled)
        // The new target applies from the next period.
        #expect(now.currentResult(h).target == 2)
        #expect(now.nextTarget(h) == 4)
        let (next, _) = try makeService(now: at(28), ctx: ctx)
        #expect(next.currentResult(h).target == 4)
    }

    @Test func setTargetSamePeriodReplaces() throws {
        let (svc, _) = try makeService()
        let h = try svc.createHabit(name: "Gym", icon: "x", colorHex: "#fff", target: 2, period: .week)
        try svc.setTarget(h, 5)
        try svc.setTarget(h, 4)
        #expect(h.targetChanges.count == 2)
        #expect(h.targetChanges.contains(TargetChange(effectiveDayKey: d(28).key, target: 4)))
        #expect(svc.currentResult(h).target == 2)
        #expect(svc.nextTarget(h) == 4)
        // Back to the current target: no pending change remains.
        try svc.setTarget(h, 2)
        #expect(h.targetChanges.count == 1)
        #expect(svc.nextTarget(h) == 2)
    }

    @Test func setTargetMonthlyStartsNextMonth() throws {
        let (svc, _) = try makeService(now: at(15))
        let h = try svc.createHabit(name: "M", icon: "x", colorHex: "#fff", target: 2, period: .month)
        try svc.setTarget(h, 3)
        #expect(h.targetChanges.contains(TargetChange(effectiveDayKey: Day(year: 2027, month: 1, day: 1).key, target: 3)))
        #expect(svc.currentResult(h).target == 2)
    }

    @Test func raisingTargetNeverLowersXP() throws {
        let (mon, ctx) = try makeService(now: at(21))
        let h = try mon.createHabit(name: "Gym", icon: "x", colorHex: "#fff", target: 3, period: .week)
        for _ in 0..<3 { try mon.checkIn(h) }
        #expect(mon.totalXP(h) == 35)
        let (wed, _) = try makeService(now: at(23), ctx: ctx)
        try wed.setTarget(h, 5)
        #expect(wed.totalXP(h) == 35)
        #expect(wed.currentResult(h).target == 3)
        let (next, _) = try makeService(now: at(28), ctx: ctx)
        #expect(next.currentResult(h).target == 5)
        #expect(next.totalXP(h) == 35)
    }

    @Test func targetsClampToOne() throws {
        let (svc, _) = try makeService()
        let h = try svc.createHabit(name: "Z", icon: "x", colorHex: "#fff", target: 0, period: .day)
        #expect(svc.currentResult(h).target == 1)
        try svc.setTarget(h, -3)
        #expect(svc.nextTarget(h) == 1)
    }

    @Test func updateHabitWithTargetInOneCall() throws {
        let (svc, _) = try makeService()
        let h = try svc.createHabit(name: "Gym", icon: "x", colorHex: "#fff", target: 2, period: .week)
        try svc.updateHabit(h, name: "Lift", icon: "dumbbell", colorHex: "#000", target: 3)
        #expect(h.name == "Lift" && h.icon == "dumbbell" && h.colorHex == "#000")
        #expect(svc.currentResult(h).target == 2)
        #expect(svc.nextTarget(h) == 3)
    }

    @Test func longDailyHistoryTotals() throws {
        let (svc, ctx) = try makeService()
        let h = try svc.createHabit(name: "Read", icon: "book", colorHex: "#fff", target: 1, period: .day)
        let first = d(21).adding(days: -399, calendar: cal)
        h.createdAt = cal.date(from: DateComponents(year: first.year, month: first.month, day: first.day, hour: 8))!
        for i in 0..<400 {
            let row = HabitDay()
            row.dayKey = first.adding(days: i, calendar: cal).key
            row.count = 1
            ctx.insert(row)
            row.habit = h
        }
        try ctx.save()
        let all = svc.results(h, lastPeriods: Int.max)
        #expect(all.count == 400)
        #expect(all.allSatisfy { $0.count == 1 && $0.filled })
        #expect(svc.totalXP(h) == 400 * 25)
        #expect(bestRun(all) == 400)
        #expect(percentHit(Array(all.suffix(12))) == 1)
        #expect(svc.percentHit(h, lastPeriods: 12) == 1)
    }

    @Test func pausedPeriodExcluded() throws {
        let (mon, ctx) = try makeService(now: at(21))
        let h = try mon.createHabit(name: "Gym", icon: "x", colorHex: "#fff", target: 1, period: .week)
        let (c, _) = try makeService(now: at(28), ctx: ctx)
        try c.checkIn(h)
        let (wed, _) = try makeService(now: at(30), ctx: ctx)
        try wed.pause(h)
        let cur = wed.currentResult(h)
        #expect(cur.paused)
        #expect(wed.isPaused(h, on: d(30)))
        #expect(!wed.isPaused(h, on: d(29)))
        let rs = wed.results(h, lastPeriods: 12)
        #expect(rs.count == 2)
        #expect(!rs[0].paused && !rs[0].filled)
        #expect(wed.percentHit(h, lastPeriods: 12) == 0)
        #expect(wed.totalXP(h) == 25)
    }

    @Test func pauseResume() throws {
        let (a, ctx) = try makeService(now: at(21))
        let h = try a.createHabit(name: "G", icon: "x", colorHex: "#fff", target: 1, period: .day)
        try a.pause(h)
        try a.pause(h)
        #expect(h.pauseRanges.count == 1)
        try a.resume(h)
        #expect(h.pauseRanges.isEmpty)
        try a.pause(h)
        let (b, _) = try makeService(now: at(24), ctx: ctx)
        try b.resume(h)
        #expect(h.pauseRanges == [PauseRange(startKey: d(21).key, endKey: d(23).key)])
        #expect(b.isPaused(h, on: d(22)) && !b.isPaused(h, on: d(24)))
    }

    @Test func bestRunSkipsPaused() {
        func r(_ c: Int, paused: Bool = false) -> PeriodResult {
            PeriodResult(window: HabitPeriodWindow(first: Day(year: 2026, month: 1, day: 1),
                                                   last: Day(year: 2026, month: 1, day: 1)),
                         count: c, target: 1, paused: paused)
        }
        #expect(bestRun([r(1), r(0, paused: true), r(1), r(0), r(1)]) == 2)
    }

    @Test func resultsStartAtCreation() throws {
        let (svc, ctx) = try makeService(now: at(16))
        let h = try svc.createHabit(name: "G", icon: "x", colorHex: "#fff", target: 1, period: .week)
        let (now, _) = try makeService(ctx: ctx)
        #expect(now.results(h, lastPeriods: 12).count == 2)
    }

    @Test func checkedInHabitCount() throws {
        let (svc, _) = try makeService()
        let a = try svc.createHabit(name: "a", icon: "x", colorHex: "#fff", target: 1, period: .day)
        let b = try svc.createHabit(name: "b", icon: "x", colorHex: "#fff", target: 1, period: .day)
        _ = try svc.createHabit(name: "c", icon: "x", colorHex: "#fff", target: 1, period: .day)
        try svc.checkIn(a)
        try svc.checkIn(b)
        try svc.checkIn(b)
        #expect(try svc.checkedInHabitCount(on: d(21)) == 2)
    }
}
