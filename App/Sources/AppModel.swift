import AppKit
import Foundation
import Observation
import SwiftData
import TrackerCore

@Observable @MainActor
final class AppModel {
    let service: TaskService
    let calendar: Calendar
    let clock: any TrackerCore.Clock
    /// Views read this so they re-query after each mutation.
    var revision: Int = 0
    var lastError: String?
    /// Presents the New Task panel (+ button and ⌘N).
    var showNewTask = false

    init(service: TaskService, calendar: Calendar, clock: any TrackerCore.Clock) {
        self.service = service
        self.calendar = calendar
        self.clock = clock
        observeClockChanges()
    }

    /// Bumps `revision` when the day rolls over, the system clock changes, or the Mac wakes,
    /// so "today" and late states refresh without a timer.
    private func observeClockChanges() {
        let bump: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.revision += 1 }
        }
        let center = NotificationCenter.default
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange] {
            center.addObserver(forName: name, object: nil, queue: .main, using: bump)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: bump)
    }

    var today: Day { calendar.today(clock) }

    /// Formats a date with the app calendar and time zone.
    func format(_ date: Date, _ style: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        date.formatted(style(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)))
    }

    /// Runs a throwing mutation, bumps `revision`, and surfaces any error.
    /// Returns true on success so callers can keep drafts and sheets open on failure.
    @discardableResult
    func perform(_ work: () throws -> Void) -> Bool {
        defer { revision += 1 }
        do {
            try work()
            return true
        } catch {
            lastError = String(describing: error)
            return false
        }
    }

    // MARK: Shared choices

    /// Project names for the Move menu; refreshed by `RootView` on each revision.
    var projectChoices: [(id: UUID, name: String)] = []

    func refreshProjectChoices() {
        do {
            projectChoices = try service.projects().map { ($0.id, $0.name) }
        } catch {
            lastError = String(describing: error)
        }
    }

    /// Quick schedule choices shared by the When picker and the task context menu.
    /// With `hasParent`, the first choice is "Same as parent" (a subtask follows its parent).
    func quickScheduleChoices(hasParent: Bool = false) -> [(label: String, schedule: Schedule)] {
        let cal = calendar, today = today
        let sameAsParent: [(label: String, schedule: Schedule)] = hasParent ? [("Same as parent", Schedule.none)] : []
        return sameAsParent + [
            ("Today", .date(today)),
            ("Tomorrow", .date(today.adding(days: 1, calendar: cal))),
            ("This week", .week(containing: today, calendar: cal)),
            ("Next week", .week(containing: cal.startOfWeek(today).adding(days: 7, calendar: cal), calendar: cal)),
            ("This month", .month(containing: today, calendar: cal)),
            ("Next month", .month(containing: cal.endOfMonth(today).adding(days: 1, calendar: cal), calendar: cal)),
            ("Someday", Schedule.someday),
        ]
    }

    /// Completes a task, or asks first (through `confirm`) when it has open subtasks.
    func toggleCompletion(of task: TaskItem, confirm: (Int) -> Void) {
        if task.isCompleted {
            perform { try service.uncomplete(task) }
            return
        }
        let open = service.openDescendantCount(of: task)
        if open > 0 { confirm(open) } else { perform { try service.complete(task) } }
    }
}
