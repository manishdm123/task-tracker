import Testing
import Foundation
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
}
