import Foundation

public struct QuickEntry: Equatable, Sendable {
    public let title: String
    public let schedule: Schedule?

    public init(title: String, schedule: Schedule?) {
        self.title = title
        self.schedule = schedule
    }
}

private let monthNames: [String: Int] = [
    "jan": 1, "january": 1, "feb": 2, "february": 2, "mar": 3, "march": 3,
    "apr": 4, "april": 4, "may": 5, "jun": 6, "june": 6, "jul": 7, "july": 7,
    "aug": 8, "august": 8, "sep": 9, "sept": 9, "september": 9,
    "oct": 10, "october": 10, "nov": 11, "november": 11, "dec": 12, "december": 12,
]

/// Calendar weekday numbers (1 = Sunday).
private let weekdayNames: [String: Int] = [
    "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4,
    "thursday": 5, "friday": 6, "saturday": 7,
]

/// Parses one date phrase at the end (tried first) or start of `text`.
/// The phrase is removed from the title; a leading `on`/`by` before an end phrase goes too.
public func parseQuickEntry(_ text: String, today: Day, calendar: Calendar) -> QuickEntry {
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)

    // End first, then start.
    for length in [2, 1] where words.count >= length {
        let phrase = Array(words.suffix(length))
        if let schedule = match(phrase, today: today, calendar: calendar) {
            var rest = Array(words.dropLast(length))
            if let last = rest.last?.lowercased(), last == "on" || last == "by" {
                rest.removeLast()
            }
            return QuickEntry(title: rest.joined(separator: " "), schedule: schedule)
        }
    }
    for length in [2, 1] where words.count >= length {
        let phrase = Array(words.prefix(length))
        if let schedule = match(phrase, today: today, calendar: calendar) {
            return QuickEntry(title: words.dropFirst(length).joined(separator: " "), schedule: schedule)
        }
    }
    return QuickEntry(title: words.joined(separator: " "), schedule: nil)
}

private func match(_ phrase: [String], today: Day, calendar: Calendar) -> Schedule? {
    let p = phrase.map { $0.lowercased() }
    if p.count == 1 {
        switch p[0] {
        case "today": return .date(today)
        case "tomorrow": return .date(today.adding(days: 1, calendar: calendar))
        case "someday": return Schedule.someday
        default: break
        }
        if let wd = weekdayNames[p[0]] {
            let current = calendar.component(.weekday, from: today.startDate(in: calendar))
            return .date(today.adding(days: (wd - current + 7) % 7, calendar: calendar))
        }
        return nil
    }
    switch (p[0], p[1]) {
    case ("this", "week"): return .week(containing: today, calendar: calendar)
    case ("next", "week"):
        return .week(containing: today.adding(days: 7, calendar: calendar), calendar: calendar)
    case ("this", "month"): return .month(containing: today, calendar: calendar)
    case ("next", "month"):
        let first = calendar.startOfMonth(today)
        return .month(containing: first.adding(days: 32, calendar: calendar), calendar: calendar)
    default: break
    }
    if let n = Int(p[0]), let m = monthNames[p[1]] { return explicitDate(month: m, day: n, today: today, calendar: calendar) }
    if let m = monthNames[p[0]], let n = Int(p[1]) { return explicitDate(month: m, day: n, today: today, calendar: calendar) }
    return nil
}

private func explicitDate(month: Int, day: Int, today: Day, calendar: Calendar) -> Schedule? {
    func valid(_ year: Int) -> Day? {
        guard day >= 1,
              let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: first),
              range.contains(day) else { return nil }
        return Day(year: year, month: month, day: day)
    }
    guard let thisYear = valid(today.year) else { return nil }
    if thisYear >= today { return .date(thisYear) }
    return valid(today.year + 1).map { .date($0) }
}
