import Foundation

public struct Day: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    /// Creates a Day from a yyyymmdd key. Returns nil for invalid calendar dates.
    public init?(key: Int) {
        guard key > 0 else { return nil }
        let y = key / 10_000, m = (key / 100) % 100, d = key % 100
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        guard (1...12).contains(m), d >= 1,
              let date = cal.date(from: DateComponents(year: y, month: m, day: 1)),
              let range = cal.range(of: .day, in: .month, for: date),
              range.contains(d) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public var key: Int { year * 10_000 + month * 100 + day }

    public func startDate(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    public func adding(days: Int, calendar: Calendar) -> Day {
        let date = calendar.date(byAdding: .day, value: days, to: startDate(in: calendar))!
        return Day(date, calendar: calendar)
    }

    public static func < (lhs: Day, rhs: Day) -> Bool { lhs.key < rhs.key }
}
