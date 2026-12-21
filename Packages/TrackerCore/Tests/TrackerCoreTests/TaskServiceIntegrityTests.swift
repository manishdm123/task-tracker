import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct TaskServiceIntegrityTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    func makeService() throws -> (TaskService, ModelContext) {
        let ctx = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10))!
        return (TaskService(context: ctx, clock: FixedClock(now: now), calendar: cal), ctx)
    }

    func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    func mk(_ svc: TaskService, _ title: String, _ s: Schedule = .none,
            in p: Project? = nil, parent: TaskItem? = nil) throws -> TaskItem {
        try svc.createTask(title: title, schedule: s, project: p, parent: parent, firstNote: nil)
    }

    @Test func deleteProjectDetachesChildOfCompletedParent() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        let p = try svc.createProject(name: "P", icon: "folder", colorHex: "#fff")
        let open = try mk(svc, "open", in: p)
        let keptChild = try mk(svc, "kept", parent: open)
        let done = try mk(svc, "done", in: p)
        let orphan = try mk(svc, "orphan", parent: done)
        try svc.complete(done)
        try svc.deleteProject(p)
        #expect(orphan.project === general)
        #expect(orphan.parent == nil)
        #expect(open.project === general)
        #expect(keptChild.parent === open)
        #expect(keptChild.project === general)
    }

    @Test func createTaskRejectsClosedParent() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let done = try mk(svc, "done", in: g)
        try svc.complete(done)
        #expect(throws: TaskServiceError.invalidParent) { _ = try mk(svc, "c", parent: done) }
        let gone = try mk(svc, "gone", in: g)
        try svc.complete(gone)
        try svc.delete(gone)
        #expect(throws: TaskServiceError.invalidParent) { _ = try mk(svc, "c", parent: gone) }
    }

    @Test func createTaskUnderProjectlessParentUsesDefault() throws {
        let (svc, ctx) = try makeService()
        let parent = TaskItem()
        parent.title = "loose"
        ctx.insert(parent)
        try ctx.save()
        let child = try mk(svc, "c", parent: parent)
        let general = try svc.ensureDefaultProject()
        #expect(child.project === general)
    }

    @Test func deleteCompletedParentReparentsOpenChildren() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let work = try svc.createProject(name: "W", icon: "folder", colorHex: "#fff")
        let p = try mk(svc, "p", in: work)
        let c = try mk(svc, "c", parent: p)
        try svc.complete(p)
        try svc.delete(p)
        #expect(p.archived)
        #expect(c.parent == nil)
        #expect(c.project === work)
        #expect(svc.sections(for: work).flatMap(\.1).contains { $0 === c })
        _ = g
    }

    @Test func sectionsTreatOrphanedChildAsTopLevel() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let other = try svc.createProject(name: "O", icon: "folder", colorHex: "#fff")
        let doneParent = try mk(svc, "dp", in: g)
        let c1 = try mk(svc, "c1", parent: doneParent)
        try svc.complete(doneParent)
        let foreign = try mk(svc, "fp", in: other)
        let c2 = try mk(svc, "c2", parent: foreign)
        c2.project = g
        let openParent = try mk(svc, "op", in: g)
        let nested = try mk(svc, "nested", parent: openParent)
        let top = svc.sections(for: g).flatMap(\.1)
        #expect(top.contains { $0 === c1 })
        #expect(top.contains { $0 === c2 })
        #expect(!top.contains { $0 === nested })
    }

    @Test func lateCountSkipsChildrenOfLateParent() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let lp = try mk(svc, "lp", .date(d(20)), in: g)
        _ = try mk(svc, "a", parent: lp)
        _ = try mk(svc, "b", parent: lp)
        #expect(svc.lateCount(for: g) == 1)
        let ok = try mk(svc, "ok", .date(d(25)), in: g)
        _ = try mk(svc, "own", .date(d(19)), parent: ok)
        #expect(svc.lateCount(for: g) == 2)
    }

    @Test func archivedExcludedFromHistory() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let a = try mk(svc, "a", in: g)
        let b = try mk(svc, "b", in: g)
        try svc.complete(a); try svc.complete(b)
        try svc.delete(b)
        let titles = svc.completedHistory(for: g).flatMap(\.1).map(\.title)
        #expect(titles == ["a"])
        #expect(svc.progress(for: g) == (done: 1, total: 1))
    }

    @Test func renameTaskTrimsAndRejectsEmpty() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let t = try mk(svc, "old", in: g)
        try svc.renameTask(t, to: "  new  ")
        #expect(t.title == "new")
        #expect(throws: TaskServiceError.emptyTitle) { try svc.renameTask(t, to: "   ") }
        #expect(t.title == "new")
    }

    @Test func createProjectWithDeadline() throws {
        let (svc, _) = try makeService()
        let p = try svc.createProject(name: "P", icon: "folder", colorHex: "#fff", deadline: d(31))
        #expect(p.deadlineKey == 20261231)
    }

    @Test func taskLookup() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let t = try mk(svc, "t", in: g)
        #expect(try svc.task(id: t.id) === t)
        try svc.complete(t)
        #expect(try svc.canNest(under: t.id) == false)
        let o = try mk(svc, "o", in: g)
        #expect(try svc.canNest(under: o.id))
        #expect(try svc.canNest(under: UUID()) == false)
    }

    @Test func descendantIDsCoverWholeSubtree() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let p = try mk(svc, "p", in: g)
        let c = try mk(svc, "c", parent: p)
        let gc = try mk(svc, "gc", parent: c)
        let other = try mk(svc, "other", in: g)
        try svc.complete(c)
        #expect(svc.descendantIDs(of: p) == [c.id, gc.id])
        #expect(svc.descendantIDs(of: gc).isEmpty)
        #expect(!svc.descendantIDs(of: p).contains(other.id))
    }

    @Test func openChildCount() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let p = try mk(svc, "p", in: g)
        let c = try mk(svc, "c", parent: p)
        _ = try mk(svc, "gc", parent: c)
        let done = try mk(svc, "d", parent: p)
        try svc.complete(done)
        #expect(svc.openDescendantCount(of: p) == 2)
    }

    @Test func labelParts() {
        let today = d(21)  // Monday
        func p(_ s: Schedule) -> ScheduleLabelParts { scheduleLabelParts(s, today: today, calendar: cal) }
        #expect(p(.week(containing: d(23), calendar: cal)) == .thisWeek)
        #expect(p(.week(containing: d(28), calendar: cal)) == .nextWeek)
        #expect(p(.week(containing: d(14), calendar: cal)) == .weekOf(d(14)))
        #expect(p(.week(containing: Day(year: 2027, month: 1, day: 12), calendar: cal))
                == .weekOf(Day(year: 2027, month: 1, day: 11)))
        #expect(p(.month(containing: d(5), calendar: cal)) == .thisMonth)
        #expect(p(.month(containing: Day(year: 2027, month: 2, day: 1), calendar: cal))
                == .month(Day(year: 2027, month: 2, day: 1)))
        #expect(p(.someday) == .someday)
        #expect(p(Schedule.none) == .none)
        #expect(p(.date(d(21))) == .date(d(21), daysFromToday: 0))
        #expect(p(.date(d(22))) == .date(d(22), daysFromToday: 1))
        #expect(p(.date(d(19))) == .date(d(19), daysFromToday: -2))
    }
}
