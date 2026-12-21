import Foundation

public enum TrackerCalendar {
    public static func make(timeZone: TimeZone = .current) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        return cal
    }
}

extension Calendar {
    public func startOfWeek(_ d: Day) -> Day {
        let date = d.startDate(in: self)
        let weekday = component(.weekday, from: date)
        let offset = (weekday - firstWeekday + 7) % 7
        return d.adding(days: -offset, calendar: self)
    }

    public func endOfWeek(_ d: Day) -> Day {
        startOfWeek(d).adding(days: 6, calendar: self)
    }

    public func startOfMonth(_ d: Day) -> Day {
        Day(year: d.year, month: d.month, day: 1)
    }

    public func endOfMonth(_ d: Day) -> Day {
        let range = range(of: .day, in: .month, for: d.startDate(in: self))!
        return Day(year: d.year, month: d.month, day: range.count)
    }

    public func today(_ clock: Clock) -> Day {
        Day(clock.now, calendar: self)
    }
}
