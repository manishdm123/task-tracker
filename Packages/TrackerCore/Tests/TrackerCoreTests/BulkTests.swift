import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct BulkTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    /// Today is 2026-12-21.
    func makeService() throws -> (TaskService, ModelContext, Project) {
        let context = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10))!
        let svc = TaskService(context: context, clock: FixedClock(now: now), calendar: cal)
        return (svc, context, try svc.ensureDefaultProject())
    }

    func add(_ svc: TaskService, _ title: String, _ schedule: Schedule = .none,
             in project: Project? = nil, under parent: TaskItem? = nil) throws -> TaskItem {
        try svc.createTask(title: title, schedule: schedule, project: project, parent: parent, firstNote: nil)
    }

    func other(_ svc: TaskService) throws -> Project {
        try svc.createProject(name: "P2", icon: "folder", colorHex: "#111111")
    }

    func titles(_ ctx: ModelContext) throws -> Set<String> {
        Set(try ctx.fetch(FetchDescriptor<TaskItem>()).map(\.title))
    }

    // MARK: Reschedule

    @Test func bulkRescheduleRescuesLateOnly() throws {
        let (svc, ctx, _) = try makeService()
        let late = try add(svc, "late", .date(d(20)))
        let ok = try add(svc, "ok", .date(d(21)))
        try svc.bulkReschedule([late, ok], to: .someday)
        #expect(late.rescued)
        #expect(!ok.rescued)
        #expect(late.schedule == .someday && ok.schedule == .someday)
        #expect(!ctx.hasChanges)
    }

    @Test func bulkRescheduleJudgesAllBeforeChangingAny() throws {
        let (svc, _, _) = try makeService()
        let parent = try add(svc, "p", .date(d(20)))
        let child = try add(svc, "c", under: parent)
        try svc.bulkReschedule([parent, child], to: .date(d(22)))
        #expect(parent.rescued && child.rescued)
    }

    @Test func bulkRescheduleSkipsCompleted() throws {
        let (svc, _, _) = try makeService()
        let done = try add(svc, "done", .date(d(20)))
        try svc.complete(done)
        try svc.bulkReschedule([done], to: .date(d(22)))
        #expect(done.schedule == .date(d(20)))
        #expect(!done.rescued)
    }

    // MARK: Move

    @Test func bulkMoveKeepsNesting() throws {
        let (svc, ctx, _) = try makeService()
        let p2 = try other(svc)
        let parent = try add(svc, "p")
        let child = try add(svc, "c", under: parent)
        try svc.bulkMove([child, parent], to: p2)
        #expect(child.parent === parent)
        #expect(parent.project === p2 && child.project === p2)
        #expect(!ctx.hasChanges)
    }

    @Test func bulkMoveKeepsGrandchildNested() throws {
        let (svc, _, _) = try makeService()
        let p2 = try other(svc)
        let top = try add(svc, "g")
        let mid = try add(svc, "m", under: top)
        let leaf = try add(svc, "l", under: mid)
        try svc.bulkMove([leaf, top], to: p2)
        #expect(leaf.parent === mid)
        #expect(mid.parent === top)
        #expect([top, mid, leaf].allSatisfy { $0.project === p2 })
    }

    @Test func bulkMoveDetachesLoneSubtask() throws {
        let (svc, _, _) = try makeService()
        let p2 = try other(svc)
        let parent = try add(svc, "p")
        let child = try add(svc, "c", under: parent)
        try svc.bulkMove([child], to: p2)
        #expect(child.parent == nil)
        #expect(child.schedule == .someday)
        #expect(child.project === p2)
    }

    @Test func bulkMoveSameProjectIsNoOp() throws {
        let (svc, _, general) = try makeService()
        let parent = try add(svc, "p")
        let child = try add(svc, "c", under: parent)
        try svc.bulkMove([child], to: general)
        #expect(child.parent === parent)
        #expect(child.schedule == .none)
    }

    @Test func bulkMoveIgnoresCompletedAncestor() throws {
        let (svc, _, general) = try makeService()
        let p2 = try other(svc)
        let parent = try add(svc, "p")
        let child = try add(svc, "c", under: parent)
        try svc.complete(parent)
        try svc.bulkMove([parent, child], to: p2)
        #expect(parent.project === general)
        #expect(child.project === p2)
        #expect(child.parent == nil)
    }

    // MARK: Complete

    @Test func bulkCompleteSumsXP() throws {
        let (svc, ctx, _) = try makeService()
        let top = try add(svc, "t", .date(d(21)))
        let sub = try add(svc, "s", under: top)
        let late = try add(svc, "l", .date(d(20)))
        let result = try svc.bulkComplete([top, sub, late], includeOpenChildren: false)
        #expect(result.xp == 10 + 5 + 15)
        #expect(result.ids == [top.id, sub.id, late.id])
        #expect(!ctx.hasChanges)
    }

    @Test func bulkCompleteLateSubtaskOfSelectedParent() throws {
        for reversed in [false, true] {
            let (svc, _, _) = try makeService()
            let parent = try add(svc, "p", .date(d(20)))
            let child = try add(svc, "c", under: parent)
            let tasks = reversed ? [child, parent] : [parent, child]
            let result = try svc.bulkComplete(tasks, includeOpenChildren: false)
            #expect(result.xp == 15 + 15)
        }
    }

    @Test func bulkCompleteWithChildrenCountsEachOnce() throws {
        let (svc, _, _) = try makeService()
        let parent = try add(svc, "p")
        let child = try add(svc, "c", under: parent)
        let grandchild = try add(svc, "g", under: child)
        let result = try svc.bulkComplete([parent, grandchild, parent], by: Author.owner,
                                          includeOpenChildren: true)
        #expect(result.ids == [parent.id, child.id, grandchild.id])
        #expect(result.xp == 10 + 5 + 5)
    }

    @Test func bulkCompleteSkipsCompletedAndItsChildren() throws {
        let (svc, _, _) = try makeService()
        let parent = try add(svc, "p")
        let child = try add(svc, "c", under: parent)
        try svc.complete(parent)
        let result = try svc.bulkComplete([parent], includeOpenChildren: true)
        #expect(result.ids.isEmpty)
        #expect(result.xp == 0)
        #expect(!child.isCompleted)
    }

    @Test func openDescendantsOutsideSkipsSelected() throws {
        let (svc, _, _) = try makeService()
        let parent = try add(svc, "p")
        let one = try add(svc, "c1", under: parent)
        _ = try add(svc, "c2", under: parent)
        #expect(svc.openDescendantsOutside([parent, one]) == 1)
    }

    @Test func openDescendantsOutsideCountsEachOnce() throws {
        let (svc, _, _) = try makeService()
        let top = try add(svc, "g")
        let mid = try add(svc, "m", under: top)
        _ = try add(svc, "l", under: mid)
        let done = try add(svc, "done", under: top)
        try svc.complete(done)
        #expect(svc.openDescendantsOutside([top, mid, top]) == 1)
        #expect(svc.openDescendantsOutside([done]) == 0)
    }

    // MARK: Delete

    @Test func bulkDeleteParentAndChild() throws {
        for reversed in [false, true] {
            let (svc, ctx, _) = try makeService()
            let parent = try add(svc, "p")
            let open = try add(svc, "open", under: parent)
            let done = try add(svc, "done", under: parent)
            try svc.complete(done)
            let tasks = [parent, open, done]
            try svc.bulkDelete(reversed ? tasks.reversed() : tasks)
            #expect(try titles(ctx) == ["done"])
            #expect(done.archived)
            #expect(done.parent == nil)
            #expect(done.earnedXP == 5)
            #expect(!ctx.hasChanges)
        }
    }

    @Test func bulkDeleteGrandparentAndGrandchild() throws {
        let (svc, ctx, _) = try makeService()
        let top = try add(svc, "g")
        let mid = try add(svc, "m", under: top)
        let leaf = try add(svc, "l", under: mid)
        try svc.complete(mid)
        try svc.bulkDelete([leaf, mid, top, leaf])
        #expect(try titles(ctx) == ["m"])
        #expect(mid.archived)
    }

    @Test func bulkDeleteCompletedParentAndOpenChild() throws {
        for reversed in [false, true] {
            let (svc, ctx, _) = try makeService()
            let parent = try add(svc, "p")
            let child = try add(svc, "c", under: parent)
            try svc.complete(parent)
            let tasks = [child, parent]
            try svc.bulkDelete(reversed ? tasks.reversed() : tasks)
            #expect(try titles(ctx) == ["p"])
            #expect(parent.archived)
        }
    }

    // MARK: Projects and empty input

    @Test func reorderProjectsKeepsGeneralFirst() throws {
        let (svc, ctx, general) = try makeService()
        let a = try svc.createProject(name: "A", icon: "folder", colorHex: "#111111")
        let b = try svc.createProject(name: "B", icon: "folder", colorHex: "#111111")
        try svc.reorderProjects([b.id, general.id, a.id])
        #expect(b.sortOrder == 1)
        #expect(a.sortOrder == 2)
        #expect(general.sortOrder == 0)
        #expect(try svc.projects().map(\.name) == ["General", "B", "A"])
        #expect(!ctx.hasChanges)
    }

    @Test func steppedOrderStopsAtTheEnds() {
        let (a, b, c) = (UUID(), UUID(), UUID())
        #expect(steppedOrder([a, b, c], moving: b, by: -1) == [b, a, c])
        #expect(steppedOrder([a, b, c], moving: b, by: 1) == [a, c, b])
        #expect(steppedOrder([a, b, c], moving: a, by: -1) == nil)
        #expect(steppedOrder([a, b, c], moving: c, by: 1) == nil)
        #expect(steppedOrder([a, b], moving: c, by: 1) == nil)
    }

    @Test func emptyInputChangesNothing() throws {
        let (svc, ctx, general) = try makeService()
        try svc.bulkReschedule([], to: .someday)
        try svc.bulkMove([], to: general)
        #expect(try svc.bulkComplete([], includeOpenChildren: true).ids.isEmpty)
        try svc.bulkDelete([])
        try svc.reorderProjects([])
        #expect(svc.openDescendantsOutside([]) == 0)
        #expect(!ctx.hasChanges)
    }
}
