#if DEBUG
import Foundation
import SwiftData
import TrackerCore

/// Debug-only seed: the "Home Renovation" project from the mockups.
@MainActor
enum SampleData {
    static func load(model: AppModel, context: ModelContext) throws {
        let cal = model.calendar
        let today = model.today
        let now = model.clock.now
        func day(_ offset: Int) -> Day { today.adding(days: offset, calendar: cal) }
        func atDay(_ offset: Int) -> Date {
            cal.date(byAdding: .day, value: offset, to: now)!
        }
        let svc = model.service
        func service(at date: Date) -> TaskService {
            TaskService(context: context, clock: FixedClock(now: date), calendar: cal)
        }

        let p = try svc.createProject(name: "Home Renovation", icon: "house", colorHex: "#2fbf71")
        try svc.setProjectDeadline(p, Day(year: today.year + 1, month: 1, day: 31))
        try svc.updateProjectNotes(p, notes: """
            # Goal
            Finish the ground floor before the end of January.

            - Budget: 12,000
            - Contractor: Sam (call before 5 pm)
            - Keep receipts in the blue folder
            """)

        func add(_ title: String, _ s: Schedule, parent: TaskItem? = nil,
                 note: String? = nil, via: TaskService? = nil) throws -> TaskItem {
            try (via ?? svc).createTask(title: title, schedule: s, project: p, parent: parent, firstNote: note)
        }

        _ = try add("Order kitchen tiles", .date(day(-3)))
        _ = try add("Book the electrician", .week(containing: today, calendar: cal))
        let paint = try add("Paint the living room", .month(containing: today, calendar: cal))
        let s1 = try add("Buy paint", .none, parent: paint)
        _ = try add("Tape the edges", .none, parent: paint)
        _ = try add("Apply two coats", .none, parent: paint)
        try svc.complete(s1)
        let nextMonth = cal.endOfMonth(today).adding(days: 1, calendar: cal)
        _ = try add("Install garden lights", .month(containing: nextMonth, calendar: cal))
        _ = try add("Choose bathroom fixtures", .someday)
        _ = try add("Research solar panels", .someday)

        let yesterday = atDay(-1)
        let done1 = try add("Hire the contractor", .none, via: service(at: yesterday))
        try service(at: yesterday).complete(done1)
        let done2 = try add("Collect three quotes", .none, via: service(at: atDay(-5)))
        try service(at: atDay(-5)).complete(done2)

        let noted = try add("Confirm budget with the architect", .week(containing: today, calendar: cal),
                            note: "Asked for a revised estimate.", via: service(at: yesterday))
        try svc.addNote(to: noted, body: "Estimate arrived. **Over budget** by 8%.")
        try loadHabits(model: model, context: context)
    }

    /// "Run" 3/week (one paused week) and "Read" 1/day, with six weeks of check-ins.
    private static func loadHabits(model: AppModel, context: ModelContext) throws {
        let cal = model.calendar
        let now = model.clock.now
        func service(_ offset: Int) -> HabitService {
            let date = cal.date(byAdding: .day, value: offset, to: now)!
            return HabitService(context: context, clock: FixedClock(now: date), calendar: cal)
        }
        let run = try service(-42).createHabit(
            name: "Run", icon: "figure.run", colorHex: "#ef5da8", target: 3, period: .week)
        let read = try service(-42).createHabit(
            name: "Read", icon: "book", colorHex: "#3b8cff", target: 1, period: .day)
        try service(-21).pause(run)
        try service(-14).resume(run)
        for offset in -42...(-1) {
            let i = offset + 42
            let paused = (-21...(-15)).contains(offset)
            if !paused, [0, 2, 4].contains(i % 7), i % 11 != 3 { try service(offset).checkIn(run) }
            if i % 4 != 1 { try service(offset).checkIn(read) }
        }
    }
}
#endif
