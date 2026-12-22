import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@Suite struct ViewsTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)
    let today = Day(year: 2026, month: 12, day: 21)

    private func belongs(_ s: Schedule, _ v: TimeView, today: Day? = nil) -> Bool {
        TrackerCore.belongs(s, to: v, today: today ?? self.today, calendar: cal)
    }

    @Test func todayView() {
        let s = Schedule.date(today)
        #expect(belongs(s, .today))
        #expect(belongs(s, .thisWeek))
        #expect(belongs(s, .thisMonth))
        #expect(!belongs(.date(Day(year: 2026, month: 12, day: 22)), .today))
    }

    @Test func dropSchedulePutsTheTaskInTheView() {
        for v in TimeView.allCases where v != .upcoming {
            #expect(v.dropSchedule(today: today, calendar: cal).map { belongs($0, v) } == true)
        }
        #expect(TimeView.thisWeek.dropSchedule(today: today, calendar: cal)?.kind == .week)
        #expect(TimeView.thisMonth.dropSchedule(today: today, calendar: cal)?.kind == .month)
        #expect(TimeView.upcoming.dropSchedule(today: today, calendar: cal) == nil)
    }

    @Test func lateExcludedEverywhere() {
        let s = Schedule.date(Day(year: 2026, month: 12, day: 20))
        for v in TimeView.allCases { #expect(!belongs(s, v)) }
        #expect(projectSection(for: s, today: today, calendar: cal) == .late)
    }

    @Test func splitWeekInBothMonths() {
        let s = Schedule.week(containing: Day(year: 2026, month: 12, day: 31), calendar: cal)
        #expect(belongs(s, .thisMonth, today: Day(year: 2026, month: 12, day: 28)))
        #expect(belongs(s, .thisMonth, today: Day(year: 2027, month: 1, day: 2)))
    }

    @Test func upcomingStartsNextMonth() {
        #expect(belongs(.date(Day(year: 2027, month: 1, day: 1)), .upcoming))
        #expect(!belongs(.date(Day(year: 2027, month: 1, day: 1)), .thisMonth))
        #expect(belongs(.month(containing: Day(year: 2027, month: 1, day: 15), calendar: cal), .upcoming))
        #expect(!belongs(.date(Day(year: 2026, month: 12, day: 31)), .upcoming))
    }

    @Test func somedayOnlyInSomeday() {
        for v in TimeView.allCases { #expect(belongs(.someday, v) == (v == .someday)) }
        for v in TimeView.allCases { #expect(!belongs(Schedule.none, v)) }
        #expect(projectSection(for: .none, today: today, calendar: cal) == .someday)
        #expect(projectSection(for: .someday, today: today, calendar: cal) == .someday)
    }

    @Test func sectionsOrder() {
        #expect(projectSection(for: .date(Day(year: 2026, month: 12, day: 23)), today: today, calendar: cal) == .thisWeek)
        #expect(projectSection(for: .month(containing: today, calendar: cal), today: today, calendar: cal) == .thisMonth)
        #expect(projectSection(for: .date(Day(year: 2027, month: 1, day: 5)), today: today, calendar: cal) == .later)
        #expect(projectSection(for: .date(today), today: today, calendar: cal) == .today)
    }

    @Test func upcomingGroups() {
        func group(_ s: Schedule) -> UpcomingGroup? { upcomingGroup(for: s, today: today, calendar: cal) }
        func jan(_ d: Int) -> Day { Day(year: 2027, month: 1, day: d) }
        #expect(group(.date(jan(2))) == .week(Day(year: 2026, month: 12, day: 28)))
        #expect(group(.week(containing: jan(18), calendar: cal)) == .week(jan(18)))
        #expect(group(.date(jan(25))) == .month(jan(1)))
        #expect(group(.month(containing: jan(1), calendar: cal)) == .month(jan(1)))
        #expect(group(.date(Day(year: 2026, month: 12, day: 30))) == nil)
        #expect(group(.someday) == nil)
    }

    @Test @MainActor func timelineOrder() throws {
        let context = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10))!
        let svc = TaskService(context: context, clock: FixedClock(now: now), calendar: cal)
        let general = try svc.ensureDefaultProject()
        func add(_ title: String, _ schedule: Schedule) throws {
            _ = try svc.createTask(title: title, schedule: schedule, project: general, parent: nil, firstNote: nil)
        }
        let jan5 = Day(year: 2027, month: 1, day: 5), feb = Day(year: 2027, month: 2, day: 10)
        try add("january", .month(containing: jan5, calendar: cal))
        try add("jan 6", .date(Day(year: 2027, month: 1, day: 6)))
        try add("february", .date(feb))
        try add("jan 5", .date(jan5))

        let timeline = try svc.upcomingTimeline()
        #expect(timeline.map(\.0) == [.week(Day(year: 2027, month: 1, day: 4)),
                                      .month(Day(year: 2027, month: 1, day: 1)),
                                      .month(Day(year: 2027, month: 2, day: 1))])
        #expect(timeline.map { $0.1.map(\.title) } == [["jan 5", "jan 6"], ["january"], ["february"]])
    }

    @Test @MainActor func currentWeekAcrossMonthEndComesFirst() throws {
        let tuesday = Day(year: 2026, month: 12, day: 29)
        let jan1 = Day(year: 2027, month: 1, day: 1), jan5 = Day(year: 2027, month: 1, day: 5)
        let dec28 = Day(year: 2026, month: 12, day: 28)
        #expect(upcomingGroup(for: .date(jan1), today: tuesday, calendar: cal) == .week(dec28))

        let context = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 10))!
        let svc = TaskService(context: context, clock: FixedClock(now: now), calendar: cal)
        let general = try svc.ensureDefaultProject()
        for (title, day) in [("jan 5", jan5), ("jan 1", jan1)] {
            _ = try svc.createTask(title: title, schedule: .date(day), project: general, parent: nil, firstNote: nil)
        }

        let timeline = try svc.upcomingTimeline()
        #expect(timeline.map(\.0) == [.week(dec28), .week(Day(year: 2027, month: 1, day: 4))])
        #expect(timeline.map { $0.1.map(\.title) } == [["jan 1"], ["jan 5"]])
    }
}
