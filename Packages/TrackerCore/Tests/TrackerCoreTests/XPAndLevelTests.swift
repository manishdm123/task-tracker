import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct XPAndLevelTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }
    func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    func makeService(now: Date? = nil, ctx: ModelContext? = nil) throws -> (TaskService, ModelContext) {
        let context: ModelContext
        if let ctx { context = ctx } else {
            context = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        }
        return (TaskService(context: context, clock: FixedClock(now: now ?? at(21, 10)), calendar: cal), context)
    }

    @Test func xpTable() {
        #expect(XPRules.taskXP(isSubtask: false, wasLate: false, rescued: false) == 10)
        #expect(XPRules.taskXP(isSubtask: true, wasLate: false, rescued: false) == 5)
        #expect(XPRules.taskXP(isSubtask: false, wasLate: true, rescued: false) == 15)
        #expect(XPRules.taskXP(isSubtask: true, wasLate: true, rescued: false) == 15)
        #expect(XPRules.taskXP(isSubtask: false, wasLate: false, rescued: true) == 15)
        #expect(XPRules.taskXP(isSubtask: true, wasLate: false, rescued: true) == 15)
    }

    @Test func levelCurve() {
        #expect((1...5).map { Levels.threshold($0) } == [50, 150, 300, 500, 750])
        #expect(Levels.progress(forXP: 0) == LevelProgress(level: 1, xp: 0, floor: 0, next: 50))
        #expect(Levels.progress(forXP: 50) == LevelProgress(level: 2, xp: 50, floor: 50, next: 150))
        #expect(Levels.progress(forXP: 340) == LevelProgress(level: 4, xp: 340, floor: 300, next: 500))
    }

    @Test func completeStoresXP() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let top = try svc.createTask(title: "t", schedule: .date(d(21)), project: g, parent: nil, firstNote: nil)
        let sub = try svc.createTask(title: "s", schedule: .none, project: g, parent: top, firstNote: nil)
        let late = try svc.createTask(title: "l", schedule: .date(d(18)), project: g, parent: nil, firstNote: nil)
        let resc = try svc.createTask(title: "r", schedule: .date(d(20)), project: g, parent: nil, firstNote: nil)
        try svc.reschedule(resc, to: .date(d(22)))
        try svc.complete(sub)
        try svc.complete(top)
        try svc.complete(late)
        try svc.complete(resc)
        #expect(sub.earnedXP == 5)
        #expect(top.earnedXP == 10)
        #expect(late.earnedXP == 15)
        #expect(resc.earnedXP == 15)
    }

    @Test func uncompleteRemovesXP() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let t = try svc.createTask(title: "t", schedule: .date(d(21)), project: g, parent: nil, firstNote: nil)
        try svc.complete(t)
        #expect(t.earnedXP == 10)
        try svc.uncomplete(t)
        #expect(t.earnedXP == 0)
        try svc.complete(t)
        #expect(t.earnedXP == 10)
    }

    @Test func completeSkipsAlreadyDone() throws {
        let ctx = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        let (early, _) = try makeService(now: at(21, 9), ctx: ctx)
        let g = try early.ensureDefaultProject()
        let parent = try early.createTask(title: "p", schedule: .date(d(21)), project: g, parent: nil, firstNote: nil)
        let child = try early.createTask(title: "c", schedule: .none, project: g, parent: parent, firstNote: nil)
        try early.complete(child)
        let (later, _) = try makeService(now: at(21, 10), ctx: ctx)
        try later.complete(parent, includeOpenChildren: true)
        #expect(child.completedAt == at(21, 9))
        #expect(child.earnedXP == 5)
        #expect(parent.earnedXP == 10)
    }

    @Test func rescheduleCompletedKeepsRescued() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let t = try svc.createTask(title: "t", schedule: .date(d(18)), project: g, parent: nil, firstNote: nil)
        try svc.complete(t)
        #expect(t.rescued == false)
        try svc.reschedule(t, to: .date(d(22)))
        #expect(t.rescued == false)
    }

    @Test func backfillIsIdempotent() throws {
        let (svc, ctx) = try makeService()
        let g = try svc.ensureDefaultProject()
        let a = try svc.createTask(title: "a", schedule: .date(d(21)), project: g, parent: nil, firstNote: nil)
        let b = try svc.createTask(title: "b", schedule: .date(d(21)), project: g, parent: nil, firstNote: nil)
        try svc.complete(a)
        try svc.complete(b)
        a.earnedXP = 0
        b.earnedXP = 0
        try ctx.save()
        #expect(try svc.backfillEarnedXP() == 2)
        #expect(a.earnedXP == 10 && b.earnedXP == 10)
        #expect(try svc.backfillEarnedXP() == 0)
    }

    @Test func completeProjectEarly() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        let p = try svc.createProject(name: "P", icon: "house", colorHex: "#000000")
        let done = try svc.createTask(title: "d", schedule: .date(d(21)), project: p, parent: nil, firstNote: nil)
        let o1 = try svc.createTask(title: "o1", schedule: .date(d(21)), project: p, parent: nil, firstNote: nil)
        let o2 = try svc.createTask(title: "o2", schedule: .date(d(18)), project: p, parent: nil, firstNote: nil)
        try svc.complete(done)
        try svc.completeProject(p, openTasks: .complete)
        #expect(done.isCompleted && o1.isCompleted && o2.isCompleted)
        #expect(o1.earnedXP == 10)
        #expect(o2.earnedXP == 15)
        #expect(p.earnedXP == 50)
        #expect(p.completedAt != nil)
        #expect(try svc.completedProjects().contains { $0 === p })
        #expect(try !svc.projects().contains { $0 === p })

        let q = try svc.createProject(name: "Q", icon: "house", colorHex: "#000000")
        let m = try svc.createTask(title: "m", schedule: .date(d(21)), project: q, parent: nil, firstNote: nil)
        try svc.completeProject(q, openTasks: .move(to: general))
        #expect(m.project === general)
        #expect(!m.isCompleted)
        #expect(q.earnedXP == 50)
    }

    @Test func moveDetachesOpenSubtaskAsSomeday() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        let p = try svc.createProject(name: "P", icon: "house", colorHex: "#000000")
        let parent = try svc.createTask(title: "p", schedule: .date(d(21)), project: p, parent: nil, firstNote: nil)
        let child = try svc.createTask(title: "c", schedule: .none, project: p, parent: parent, firstNote: nil)
        try svc.complete(parent)
        #expect(!child.isCompleted)
        try svc.completeProject(p, openTasks: .move(to: general))
        #expect(child.project === general)
        #expect(child.parent == nil)
        #expect(child.schedule == .someday)
        #expect(!child.isCompleted)
    }

    @Test func moveTakesCompletedChildrenAlong() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        let p = try svc.createProject(name: "P", icon: "house", colorHex: "#000000")
        let parent = try svc.createTask(title: "p", schedule: .date(d(21)), project: p, parent: nil, firstNote: nil)
        let child = try svc.createTask(title: "c", schedule: .none, project: p, parent: parent, firstNote: nil)
        try svc.complete(child)
        let doneAt = child.completedAt
        try svc.completeProject(p, openTasks: .move(to: general))
        #expect(parent.project === general)
        #expect(child.project === general)
        #expect(child.parent === parent)
        #expect(child.completedAt == doneAt)
        #expect(child.earnedXP == 5)
    }

    @Test func defaultProjectCannotComplete() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        #expect(throws: TaskServiceError.cannotCompleteDefault) {
            try svc.completeProject(g, openTasks: .complete)
        }
    }

    @Test func reopenProjectRemovesXP() throws {
        let (svc, _) = try makeService()
        let p = try svc.createProject(name: "P", icon: "house", colorHex: "#000000")
        try svc.completeProject(p, openTasks: .complete)
        try svc.reopenProject(p)
        #expect(p.earnedXP == 0)
        #expect(p.completedAt == nil)
        #expect(try svc.projects().contains { $0 === p })
        #expect(try svc.completedProjects().isEmpty)
    }
}
