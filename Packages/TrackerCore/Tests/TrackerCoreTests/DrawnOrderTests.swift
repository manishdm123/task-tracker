import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct DrawnOrderTests {
    @Test func nestedSubtasksFollowTheirParentAndHeldRowsAreSkipped() throws {
        let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)
        let context = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10))!
        let svc = TaskService(context: context, clock: FixedClock(now: now), calendar: cal)
        let project = try svc.ensureDefaultProject()
        func add(_ title: String, under parent: TaskItem? = nil) throws -> TaskItem {
            try svc.createTask(title: title, schedule: .none, project: project, parent: parent, firstNote: nil)
        }
        let a = try add("a"), b = try add("b")
        let a1 = try add("a1", under: a), a2 = try add("a2", under: a)
        let a1x = try add("a1x", under: a1)
        a1.sortOrder = 2
        a2.sortOrder = 1
        #expect(svc.openIDsInDrawnOrder([a, b], held: []) == [a, a2, a1, a1x, b].map(\.id))

        try svc.complete(a2)
        #expect(svc.nestedSubtasks(of: a, held: []).map(\.title) == ["a1"])
        #expect(svc.nestedSubtasks(of: a, held: [a2.id]).map(\.title) == ["a2", "a1"])
        #expect(svc.openIDsInDrawnOrder([a, b], held: [a2.id]) == [a, a1, a1x, b].map(\.id))
    }
}
