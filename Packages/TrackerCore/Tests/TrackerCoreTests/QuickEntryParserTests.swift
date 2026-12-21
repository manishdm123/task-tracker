import Testing
import Foundation
@testable import TrackerCore

@Suite struct QuickEntryParserTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)
    let today = Day(year: 2026, month: 12, day: 21)

    func parse(_ s: String) -> QuickEntry { parseQuickEntry(s, today: today, calendar: cal) }

    @Test func tomorrowAtEnd() {
        let e = parse("Pay rent tomorrow")
        #expect(e.title == "Pay rent")
        #expect(e.schedule == .date(Day(year: 2026, month: 12, day: 22)))
    }

    @Test func tomorrowAtStart() {
        let e = parse("Tomorrow call mom")
        #expect(e.title == "call mom")
        #expect(e.schedule == .date(Day(year: 2026, month: 12, day: 22)))
    }

    @Test func thisWeek() {
        let e = parse("Fix bike this week")
        #expect(e.title == "Fix bike")
        #expect(e.schedule == .week(containing: today, calendar: cal))
    }

    @Test func nextWeek() {
        let e = parse("Fix bike next week")
        #expect(e.schedule == .week(containing: Day(year: 2026, month: 12, day: 28), calendar: cal))
    }

    @Test func nextMonth() {
        let e = parse("Book flights next month")
        #expect(e.title == "Book flights")
        #expect(e.schedule == .month(containing: Day(year: 2027, month: 1, day: 1), calendar: cal))
    }

    @Test func thisMonth() {
        #expect(parse("Budget this month").schedule == .month(containing: today, calendar: cal))
    }

    @Test func explicitDateWithBy() {
        let e = parse("Renew passport by 12 Jan")
        #expect(e.title == "Renew passport")
        #expect(e.schedule == .date(Day(year: 2027, month: 1, day: 12)))
    }

    @Test func explicitDateForms() {
        let d = Day(year: 2027, month: 3, day: 5)
        #expect(parse("Taxes on mar 5").schedule == .date(d))
        #expect(parse("Taxes 5 march").schedule == .date(d))
        #expect(parse("Taxes on mar 5").title == "Taxes")
        #expect(parse("x 3 sept").schedule == .date(Day(year: 2027, month: 9, day: 3)))
        #expect(parse("x dec 25").schedule == .date(Day(year: 2026, month: 12, day: 25)))
        #expect(parse("x 21 dec").schedule == .date(today))
    }

    @Test func invalidDateNotParsed() {
        let e = parse("Party 31 feb")
        #expect(e.title == "Party 31 feb")
        #expect(e.schedule == nil)
    }

    @Test func weekdays() {
        #expect(parse("Dentist friday").schedule == .date(Day(year: 2026, month: 12, day: 25)))
        #expect(parse("Standup monday").schedule == .date(today))
        #expect(parse("Run sunday").schedule == .date(Day(year: 2026, month: 12, day: 27)))
        #expect(parse("Tuesday gym").schedule == .date(Day(year: 2026, month: 12, day: 22)))
    }

    @Test func someday() {
        let e = parse("Learn piano someday")
        #expect(e.title == "Learn piano")
        #expect(e.schedule == .someday)
    }

    @Test func middlePhraseIgnored() {
        let e = parse("Plan next month budget review")
        #expect(e.title == "Plan next month budget review")
        #expect(e.schedule == nil)
    }

    @Test func wholeWordsOnly() {
        let e = parse("Buy todayish snacks")
        #expect(e.schedule == nil)
        #expect(parse("Do todayish").schedule == nil)
    }

    @Test func onlyPhrase() {
        let e = parse("tomorrow")
        #expect(e.title == "")
        #expect(e.schedule == .date(Day(year: 2026, month: 12, day: 22)))
    }

    @Test func onByKeptWhenNoMatch() {
        #expect(parse("Meet by the lake").title == "Meet by the lake")
    }

    @Test func onlyOnePhrase() {
        let e = parse("tomorrow call mom today")
        #expect(e.title == "tomorrow call mom")
        #expect(e.schedule == .date(today))
    }

    @Test func blank() {
        let e = parse("   ")
        #expect(e.title == "")
        #expect(e.schedule == nil)
    }
}
