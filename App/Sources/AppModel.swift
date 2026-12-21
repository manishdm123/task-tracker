import Foundation
import Observation
import SwiftData
import TrackerCore

@Observable @MainActor
final class AppModel {
    let service: TaskService
    let calendar: Calendar
    /// Views read this so they re-query after each mutation.
    var revision: Int = 0
    var lastError: String?

    init(service: TaskService, calendar: Calendar) {
        self.service = service
        self.calendar = calendar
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
