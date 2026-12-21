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
    }

    var today: Day { calendar.today(clock) }

    /// Formats a date with the app calendar and time zone.
    func format(_ date: Date, _ style: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        date.formatted(style(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)))
    }

    /// Runs a throwing mutation, bumps `revision`, and surfaces any error.
    func perform(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            lastError = String(describing: error)
        }
        revision += 1
    }
}
