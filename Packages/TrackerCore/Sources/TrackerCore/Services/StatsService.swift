import Foundation
import SwiftData

public enum StatsPeriod: String, CaseIterable, Sendable { case week, month, year }

public struct PeriodStats: Sendable {
    public let first: Day
    public let last: Day
    /// Tasks completed in the period.
    public let done: Int
    /// Tasks whose schedule window ends in the period, done or not.
    public let planned: Int
    public let xp: Int
    public let goalDaysMet: Int
    public let goalDaysElapsed: Int
    public let freezesUsed: Int
    public let rescued: Int
    public let ringsFilled: Int
    public let bars: [StatsBar]
}

public struct StatsBar: Sendable {
    public let first: Day
    public let last: Day
    /// The daily goal's count: tasks completed plus habits checked in.
    public let count: Int
    /// Nil for the week bars of a year.
    public let status: DayStatus?
}

public struct StatsReport: Sendable {
    public let current: PeriodStats
    /// For the current period, covers the same number of elapsed days.
    public let previous: PeriodStats
}

public struct OverviewCard {
    public let view: TimeView
    public let open: [TaskItem]
    public let doneCount: Int
}

public struct OverviewNow {
    public let cards: [OverviewCard]
    public let lateByProject: [(project: Project, late: Int)]
}

@MainActor
public final class StatsService {
    private let context: ModelContext
    private let clock: Clock
    private let calendar: Calendar
    private let tasks: TaskService
    private let habits: HabitService
    private let game: GameService

    public init(context: ModelContext, clock: Clock, calendar: Calendar,
                tasks: TaskService, habits: HabitService, game: GameService) {
        self.context = context
        self.clock = clock
        self.calendar = calendar
        self.tasks = tasks
        self.habits = habits
        self.game = game
    }

    private var today: Day { calendar.today(clock) }

    // MARK: Periods

    private func window(_ p: StatsPeriod, containing d: Day) -> HabitPeriodWindow {
        switch p {
        case .week: periodWindow(containing: d, period: .week, calendar: calendar)
        case .month: periodWindow(containing: d, period: .month, calendar: calendar)
        case .year: HabitPeriodWindow(first: Day(year: d.year, month: 1, day: 1),
                                      last: Day(year: d.year, month: 12, day: 31))
        }
    }

    private func window(_ p: StatsPeriod, before w: HabitPeriodWindow) -> HabitPeriodWindow {
        window(p, containing: w.first.adding(days: -1, calendar: calendar))
    }

    private func days(_ first: Day, _ last: Day) -> [Day] {
        var out: [Day] = []
        var d = first
        while d <= last {
            out.append(d)
            d = d.adding(days: 1, calendar: calendar)
        }
        return out
    }

    // MARK: Report

    /// Day-keyed data shared by both periods of a report.
    private struct History {
        var done: [Int: Int] = [:]
        var planned: [Int: Int] = [:]
        var rescued: [Int: Int] = [:]
        var xp: [Int: Int] = [:]
        var counts: [Int: Int] = [:]
        var status: [Int: DayStatus] = [:]
        var habitResults: [[PeriodResult]] = []
    }

    /// `offset` 0 is the current period, -1 one earlier. A positive offset counts as 0.
    public func report(_ p: StatsPeriod, offset: Int = 0) throws -> StatsReport {
        var current = window(p, containing: today)
        for _ in min(offset, 0)..<0 { current = window(p, before: current) }
        var previous = window(p, before: current)
        if offset >= 0 {
            // Compare the same number of elapsed days.
            let elapsed = days(current.first, today).count
            let last = days(previous.first, previous.last).prefix(elapsed).last ?? previous.last
            previous = HabitPeriodWindow(first: previous.first, last: last)
        }
        let history = try history(from: previous.first, to: current.last)
        return StatsReport(current: stats(p, current, history),
                           previous: stats(p, previous, history))
    }

    private func history(from: Day, to: Day) throws -> History {
        var h = History()
        let allTasks = try context.fetch(FetchDescriptor<TaskItem>())
        for t in allTasks {
            let completed = game.completionDay(t)
            if let key = completed?.key {
                h.done[key, default: 0] += 1
                h.xp[key, default: 0] += t.earnedXP
                if t.earnedXP == XPRules.lateOrRescued { h.rescued[key, default: 0] += 1 }
            }
            if completed != nil || !t.archived,
               let end = tasks.effectiveSchedule(t).lastDay(calendar: calendar) {
                h.planned[end.key, default: 0] += 1
            }
        }
        for project in try context.fetch(FetchDescriptor<Project>()) {
            guard let date = project.completedAt else { continue }
            h.xp[Day(date, calendar: calendar).key, default: 0] += project.earnedXP
        }
        for habit in try habits.habits(includeArchived: true) {
            h.habitResults.append(habits.results(habit, lastPeriods: Int.max))
            h.xp.merge(habits.xpByDay(habit), uniquingKeysWith: +)
        }
        h.counts = try game.completionCounts(tasks: allTasks)
        for entry in try game.dayStatuses(from: from, to: to, counts: h.counts) {
            h.status[entry.day.key] = entry.status
        }
        return h
    }

    private func stats(_ p: StatsPeriod, _ w: HabitPeriodWindow, _ h: History) -> PeriodStats {
        let range = days(w.first, w.last)
        func sum(_ values: [Int: Int]) -> Int { range.reduce(0) { $0 + values[$1.key, default: 0] } }
        func count(_ statuses: DayStatus...) -> Int {
            range.filter { d in h.status[d.key].map(statuses.contains) ?? false }.count
        }
        return PeriodStats(
            first: w.first, last: w.last,
            done: sum(h.done), planned: sum(h.planned), xp: sum(h.xp),
            goalDaysMet: count(.met), goalDaysElapsed: count(.met, .frozen, .missed),
            freezesUsed: count(.frozen), rescued: sum(h.rescued),
            ringsFilled: ringsFilled(w, h), bars: bars(p, range, h))
    }

    /// Filled, non-paused habit periods that end in `w`. When `w` includes today,
    /// a current period that is already filled counts too.
    private func ringsFilled(_ w: HabitPeriodWindow, _ h: History) -> Int {
        let includesToday = w.first <= today && today <= w.last
        return h.habitResults.joined().filter { r in
            guard r.filled && !r.paused else { return false }
            if r.window.last >= w.first && r.window.last <= w.last { return true }
            return includesToday && r.window.first <= today && today <= r.window.last
        }.count
    }

    /// One bar per day; for a year, one per Monday week, clipped to the range.
    private func bars(_ p: StatsPeriod, _ range: [Day], _ h: History) -> [StatsBar] {
        guard p == .year else {
            return range.map {
                StatsBar(first: $0, last: $0, count: h.counts[$0.key, default: 0], status: h.status[$0.key])
            }
        }
        var weeks: [[Day]] = []
        for d in range {
            if weeks.isEmpty || calendar.startOfWeek(d) == d { weeks.append([]) }
            weeks[weeks.count - 1].append(d)
        }
        return weeks.map { week in
            StatsBar(first: week[0], last: week[week.count - 1],
                     count: week.reduce(0) { $0 + h.counts[$1.key, default: 0] }, status: nil)
        }
    }

    // MARK: Overview

    public func overviewNow() throws -> OverviewNow {
        // Archived tasks count in history, but in no list or card.
        let completedDays = try context.fetch(FetchDescriptor<TaskItem>())
            .filter { !$0.archived }
            .compactMap(game.completionDay)
        let ranges: [(TimeView, HabitPeriodWindow)] = [
            (.today, periodWindow(containing: today, period: .day, calendar: calendar)),
            (.thisWeek, window(.week, containing: today)),
            (.thisMonth, window(.month, containing: today)),
        ]
        let cards = try ranges.map { view, w in
            OverviewCard(view: view, open: try tasks.openTasks(in: view),
                         doneCount: completedDays.filter { $0 >= w.first && $0 <= w.last }.count)
        }
        let late = try tasks.projects().map { (project: $0, late: tasks.lateCount(for: $0)) }
        return OverviewNow(cards: cards, lateByProject: late)
    }
}
