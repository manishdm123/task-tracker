import Testing
import Foundation
@testable import TrackerCore

@Suite struct ScheduleTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    @Test func dateLateAfterDay() {
        let s = Schedule.date(Day(year: 2026, month: 12, day: 21))
        #expect(s.isLate(today: Day(year: 2026, month: 12, day: 21), calendar: cal) == false)
        #expect(s.isLate(today: Day(year: 2026, month: 12, day: 22), calendar: cal) == true)
        #expect(s.daysLate(today: Day(year: 2026, month: 12, day: 24), calendar: cal) == 3)
        #expect(s.daysLate(today: Day(year: 2026, month: 12, day: 21), calendar: cal) == 0)
    }

    @Test func weekLateAfterSunday() {
        let s = Schedule.week(containing: Day(year: 2026, month: 12, day: 23), calendar: cal)
        #expect(s.anchor == Day(year: 2026, month: 12, day: 21))
        #expect(s.isLate(today: Day(year: 2026, month: 12, day: 27), calendar: cal) == false)
        #expect(s.isLate(today: Day(year: 2026, month: 12, day: 28), calendar: cal) == true)
    }

    @Test func splitWeekLateOnlyAfterJan3() {
        let s = Schedule.week(containing: Day(year: 2026, month: 12, day: 31), calendar: cal)
        #expect(s.isLate(today: Day(year: 2027, month: 1, day: 3), calendar: cal) == false)
        #expect(s.isLate(today: Day(year: 2027, month: 1, day: 4), calendar: cal) == true)
    }

    @Test func monthLateAfterLastDay() {
        let s = Schedule.month(containing: Day(year: 2028, month: 2, day: 10), calendar: cal)
        #expect(s.anchor == Day(year: 2028, month: 2, day: 1))
        #expect(s.isLate(today: Day(year: 2028, month: 2, day: 29), calendar: cal) == false)
        #expect(s.isLate(today: Day(year: 2028, month: 3, day: 1), calendar: cal) == true)
    }

    @Test func somedayAndNoneNeverLate() {
        let far = Day(year: 2099, month: 1, day: 1)
        #expect(Schedule.someday.isLate(today: far, calendar: cal) == false)
        #expect(Schedule.none.isLate(today: far, calendar: cal) == false)
        #expect(Schedule.someday.firstDay(calendar: cal) == nil)
        #expect(Schedule.none.lastDay(calendar: cal) == nil)
    }

    @Test func subtaskInheritsParent() {
        let x = Day(year: 2026, month: 12, day: 21)
        #expect(Schedule.effective(own: .none, parent: .date(x)) == .date(x))
        #expect(Schedule.effective(own: .someday, parent: .date(x)) == .someday)
        #expect(Schedule.effective(own: .none, parent: nil) == .none)
    }

    @Test func roundTripEveryKind() {
        let d = Day(year: 2026, month: 12, day: 23)
        let all: [Schedule] = [
            .date(d),
            .week(containing: d, calendar: cal),
            .month(containing: d, calendar: cal),
            Schedule.someday,
            Schedule.none,
        ]
        for s in all {
            #expect(Schedule(kind: s.kind, anchor: s.anchor) == s)
        }
    }

    @Test func inconsistentPairsBecomeNone() {
        let d = Day(year: 2026, month: 12, day: 21)
        #expect(Schedule(kind: .week, anchor: nil) == Schedule.none)
        #expect(Schedule(kind: .someday, anchor: d) == Schedule.none)
        #expect(Schedule(kind: .none, anchor: d) == Schedule.none)
    }
}
