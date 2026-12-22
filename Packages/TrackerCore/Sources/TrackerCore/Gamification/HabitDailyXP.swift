import Foundation

/// Splits a period's habit XP over its days: +5 per check-in up to the target,
/// +20 on the day the count reaches the target. `counts` maps day key to check-ins.
/// The sum equals `habitXP(for: result)`.
public func habitXPByDay(result: PeriodResult, counts: [Int: Int], calendar: Calendar) -> [Int: Int] {
    var xpByDay: [Int: Int] = [:]
    var total = 0
    var day = result.window.first
    while day <= result.window.last {
        let before = total
        total += counts[day.key, default: 0]
        var xp = XPRules.checkIn * (min(total, result.target) - min(before, result.target))
        if before < result.target && total >= result.target { xp += XPRules.ringBonus }
        if xp > 0 { xpByDay[day.key] = xp }
        day = day.adding(days: 1, calendar: calendar)
    }
    return xpByDay
}
