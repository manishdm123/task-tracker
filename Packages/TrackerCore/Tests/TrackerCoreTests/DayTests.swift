import Testing
import Foundation
@testable import TrackerCore

@Suite struct DayTests {
    @Test func keyRoundTrip() {
        #expect(Day(year: 2026, month: 12, day: 21).key == 20261221)
        #expect(Day(key: 20261221) == Day(year: 2026, month: 12, day: 21))
        #expect(Day(key: 20261341) == nil)
    }

    @Test func weekIsMondayToSunday() {
        let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)
        let mon = Day(year: 2026, month: 12, day: 21)
        #expect(cal.startOfWeek(mon) == mon)
        #expect(cal.endOfWeek(mon) == Day(year: 2026, month: 12, day: 27))
        #expect(cal.startOfWeek(Day(year: 2026, month: 12, day: 27)) == mon)
    }

    @Test func weekAcrossYear() {
        let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)
        let d = Day(year: 2026, month: 12, day: 31)
        #expect(cal.startOfWeek(d) == Day(year: 2026, month: 12, day: 28))
        #expect(cal.endOfWeek(d) == Day(year: 2027, month: 1, day: 3))
    }

    @Test func monthBounds() {
        let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)
        let d = Day(year: 2028, month: 2, day: 10)
        #expect(cal.startOfMonth(d) == Day(year: 2028, month: 2, day: 1))
        #expect(cal.endOfMonth(d) == Day(year: 2028, month: 2, day: 29))
    }

    @Test func dayFromDateUsesTimeZone() {
        let date = Date(timeIntervalSince1970: 1_797_895_800) // 2026-12-21T23:30:00Z
        let iso = ISO8601DateFormatter().date(from: "2026-12-21T23:30:00Z")!
        #expect(date == iso)
        let kolkata = TrackerCalendar.make(timeZone: TimeZone(identifier: "Asia/Kolkata")!)
        let ny = TrackerCalendar.make(timeZone: TimeZone(identifier: "America/New_York")!)
        #expect(Day(iso, calendar: kolkata) == Day(year: 2026, month: 12, day: 22))
        #expect(Day(iso, calendar: ny) == Day(year: 2026, month: 12, day: 21))
    }

    @Test func addingDaysAcrossDST() {
        let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "Europe/Berlin")!)
        let d = Day(year: 2027, month: 3, day: 27)
        #expect(d.adding(days: 1, calendar: cal) == Day(year: 2027, month: 3, day: 28))
        #expect(d.adding(days: 2, calendar: cal) == Day(year: 2027, month: 3, day: 29))
    }

    @Test func clockAndToday() {
        let iso = ISO8601DateFormatter().date(from: "2026-12-21T23:30:00Z")!
        let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "Asia/Kolkata")!)
        #expect(cal.today(FixedClock(now: iso)) == Day(year: 2026, month: 12, day: 22))
        _ = SystemClock().now
    }
}
