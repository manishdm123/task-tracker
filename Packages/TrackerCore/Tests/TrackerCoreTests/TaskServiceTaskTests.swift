import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct TaskServiceTaskTests {
    let cal = TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    func at(_ d: Int, _ h: Int, _ m: Int = 0, _ s: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m, second: s))!
    }

    func makeService(now: Date? = nil, ctx: ModelContext? = nil) throws -> (TaskService, ModelContext) {
        let context: ModelContext
        if let ctx { context = ctx } else {
            context = ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
        }
        return (TaskService(context: context, clock: FixedClock(now: now ?? at(21, 10)), calendar: cal), context)
    }

    func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    @Test func subtaskTakesParentProject() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        let home = try svc.createProject(name: "Home", icon: "house", colorHex: "#000000")
        let parent = try svc.createTask(title: "p", schedule: .none, project: home, parent: nil, firstNote: nil)
        let child = try svc.createTask(title: "c", schedule: .none, project: general, parent: parent, firstNote: nil)
        #expect(child.project?.name == "Home")
    }

    @Test func todayListExcludesLate() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        let a = try svc.createTask(title: "a", schedule: .date(d(21)), project: general, parent: nil, firstNote: nil)
        _ = try svc.createTask(title: "b", schedule: .date(d(20)), project: general, parent: nil, firstNote: nil)
        let today = try svc.openTasks(in: .today)
        #expect(today.count == 1)
        #expect(today[0] === a)
        #expect(svc.lateCount(for: general) == 1)
    }

    @Test func rescheduleLateSetsRescued() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let late = try svc.createTask(title: "l", schedule: .date(d(20)), project: g, parent: nil, firstNote: nil)
        let ok = try svc.createTask(title: "o", schedule: .date(d(21)), project: g, parent: nil, firstNote: nil)
        try svc.reschedule(late, to: .date(d(22)))
        try svc.reschedule(ok, to: .date(d(22)))
        #expect(late.rescued)
        #expect(!ok.rescued)
    }

    @Test func moveSubtaskDetaches() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let work = try svc.createProject(name: "Work", icon: "briefcase", colorHex: "#111111")
        let parent = try svc.createTask(title: "p", schedule: .none, project: g, parent: nil, firstNote: nil)
        let child = try svc.createTask(title: "c", schedule: .none, project: nil, parent: parent, firstNote: nil)
        try svc.move(child, to: work)
        #expect(child.parent == nil)
        #expect(child.project === work)
        #expect(!(parent.children ?? []).contains { $0 === child })
    }

    @Test func moveParentMovesSubtree() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let work = try svc.createProject(name: "Work", icon: "briefcase", colorHex: "#111111")
        let parent = try svc.createTask(title: "p", schedule: .none, project: g, parent: nil, firstNote: nil)
        let c1 = try svc.createTask(title: "c1", schedule: .none, project: nil, parent: parent, firstNote: nil)
        let c2 = try svc.createTask(title: "c2", schedule: .none, project: nil, parent: parent, firstNote: nil)
        try svc.move(parent, to: work)
        #expect([parent, c1, c2].allSatisfy { $0.project === work })
    }

    @Test func deleteCompletedArchives() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let t = try svc.createTask(title: "t", schedule: .date(d(21)), project: g, parent: nil, firstNote: nil)
        try svc.complete(t)
        try svc.delete(t)
        #expect(t.archived)
        #expect(svc.completedHistory(for: g, limit: nil).flatMap(\.1).count == 1)
        #expect(try svc.openTasks(in: .today).isEmpty)
    }

    @Test func deleteOpenKeepsCompletedChildren() throws {
        let (svc, ctx) = try makeService()
        let g = try svc.ensureDefaultProject()
        let p = try svc.createTask(title: "p", schedule: .none, project: g, parent: nil, firstNote: nil)
        let done = try svc.createTask(title: "d", schedule: .none, project: nil, parent: p, firstNote: nil)
        _ = try svc.createTask(title: "o", schedule: .none, project: nil, parent: p, firstNote: nil)
        try svc.complete(done)
        try svc.delete(p)
        let all = try ctx.fetch(FetchDescriptor<TaskItem>())
        #expect(all.count == 1)
        #expect(all[0].archived)
        #expect(all[0].parent == nil)
    }

    @Test func completeWithChildren() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let p = try svc.createTask(title: "p", schedule: .none, project: g, parent: nil, firstNote: nil)
        let c = try svc.createTask(title: "c", schedule: .none, project: nil, parent: p, firstNote: nil)
        let gc = try svc.createTask(title: "gc", schedule: .none, project: nil, parent: c, firstNote: nil)
        try svc.complete(p, by: .agent("bot"), includeOpenChildren: true)
        #expect(p.completedAt != nil)
        #expect(c.completedAt == p.completedAt)
        #expect(gc.completedAt == p.completedAt)
        #expect(p.completedByRaw == "agent:bot")
        try svc.uncomplete(p)
        #expect(p.completedAt == nil && p.completedByRaw == nil)
    }

    @Test func noteLogNewestFirst() throws {
        let (svc9, ctx) = try makeService(now: at(21, 9))
        let g = try svc9.ensureDefaultProject()
        let t = try svc9.createTask(title: "t", schedule: .none, project: g, parent: nil, firstNote: nil)
        try svc9.addNote(to: t, body: "9")
        let (svc10, _) = try makeService(now: at(21, 10), ctx: ctx)
        try svc10.addNote(to: t, body: "10")
        let (svc11, _) = try makeService(now: at(21, 11), ctx: ctx)
        try svc11.addNote(to: t, body: "11")
        #expect(svc11.noteLog(for: t).map(\.body) == ["11", "10", "9"])
    }

    @Test func noteLocksAtMidnight() throws {
        let (svcA, ctx) = try makeService(now: at(21, 23, 50))
        let g = try svcA.ensureDefaultProject()
        let t = try svcA.createTask(title: "t", schedule: .none, project: g, parent: nil, firstNote: nil)
        let e = try svcA.addNote(to: t, body: "x")
        let (svcB, _) = try makeService(now: at(21, 23, 59, 59), ctx: ctx)
        #expect(svcB.isEditable(e))
        try svcB.editNote(e, body: "y")
        #expect(e.body == "y" && e.editedAt == at(21, 23, 59, 59))
        let (svcC, _) = try makeService(now: at(22, 0), ctx: ctx)
        #expect(!svcC.isEditable(e))
        #expect(throws: TaskServiceError.noteLocked) { try svcC.editNote(e, body: "z") }
    }

    @Test func sectionsForProject() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        for s in [Schedule.date(d(20)), .date(d(21)), .date(d(23)), .none, .someday] {
            _ = try svc.createTask(title: "t", schedule: s, project: g, parent: nil, firstNote: nil)
        }
        #expect(svc.sections(for: g).map(\.0) == [.late, .today, .thisWeek, .noDate, .someday])
    }

    @Test func deleteOpenRemovesOpenUnderCompleted() throws {
        let (svc, ctx) = try makeService()
        let g = try svc.ensureDefaultProject()
        let p = try svc.createTask(title: "P", schedule: .none, project: g, parent: nil, firstNote: nil)
        let c = try svc.createTask(title: "C", schedule: .none, project: nil, parent: p, firstNote: nil)
        _ = try svc.createTask(title: "G", schedule: .none, project: nil, parent: c, firstNote: nil)
        try svc.complete(c)
        try svc.delete(p)
        let all = try ctx.fetch(FetchDescriptor<TaskItem>())
        #expect(all.count == 1)
        #expect(all[0].title == "C" && all[0].archived && all[0].parent == nil)
    }

    @Test func historyGroupsNewestFirstAndProgress() throws {
        let (svcA, ctx) = try makeService(now: at(19, 9))
        let g = try svcA.ensureDefaultProject()
        let a = try svcA.createTask(title: "a", schedule: .none, project: g, parent: nil, firstNote: nil)
        let b = try svcA.createTask(title: "b", schedule: .none, project: g, parent: nil, firstNote: nil)
        let sub = try svcA.createTask(title: "sub", schedule: .none, project: nil, parent: b, firstNote: nil)
        let arch = try svcA.createTask(title: "arch", schedule: .none, project: g, parent: nil, firstNote: nil)
        _ = try svcA.createTask(title: "open", schedule: .none, project: g, parent: nil, firstNote: nil)
        try svcA.complete(a)
        try svcA.complete(arch)
        try svcA.delete(arch)
        let (svcB, _) = try makeService(now: at(20, 9), ctx: ctx)
        try svcB.complete(sub)
        let (svcC, _) = try makeService(now: at(21, 9), ctx: ctx)
        try svcC.complete(b)
        // non-archived: a, b, sub, open = 4 total; done = a, b, sub = 3
        #expect(svcC.progress(for: g) == (done: 3, total: 4))
        let h = svcC.completedHistory(for: g, limit: nil)
        #expect(h.map(\.0) == [d(21), d(20), d(19)])
        let day19 = Set(h[2].1.map(\.title))
        #expect(day19 == ["a", "arch"])
        #expect(h[1].1.map(\.title) == ["sub"])
        let limited = svcC.completedHistory(for: g, limit: 1)
        #expect(limited.count == 1 && limited[0].1.count == 1 && limited[0].1[0] === b)
    }

    @Test func openTasksOrderAndInheritance() throws {
        let (svc, ctx) = try makeService()
        let g = try svc.ensureDefaultProject()
        func mk(_ title: String, _ s: Schedule, parent: TaskItem? = nil) throws -> TaskItem {
            try svc.createTask(title: title, schedule: s, project: g, parent: parent, firstNote: nil)
        }
        let w23 = try mk("w23", .date(d(23)))
        let w22 = try mk("w22", .date(d(22)))
        let sameLow = try mk("sameLow", .date(d(22)))
        let sameHigh = try mk("sameHigh", .date(d(22)))
        sameLow.sortOrder = 1; sameHigh.sortOrder = 5; w22.sortOrder = 3
        // equal sortOrder: createdAt decides
        let (later, _) = try makeService(now: at(21, 11), ctx: ctx)
        let tie = try later.createTask(title: "tie", schedule: .date(d(22)), project: g, parent: nil, firstNote: nil)
        tie.sortOrder = 3
        _ = try mk("sub", .date(d(24)), parent: w23)
        _ = try mk("week", .week(containing: d(21), calendar: cal))
        let lateParent = try mk("lp", .date(d(20)))
        let lateSub = try mk("ls", Schedule.none, parent: lateParent)
        let ordered = try svc.openTasks(in: .thisWeek).map(\.title)
        // week starts Mon 21 Dec; first days: week=21, 22s, 23, 24
        #expect(ordered == ["week", "sameLow", "w22", "tie", "sameHigh", "w23", "sub"])
        #expect(try svc.openTasks(in: .today).isEmpty)
        #expect(svc.isLate(lateSub))
        #expect(!(try svc.openTasks(in: .today)).contains { $0 === lateSub })
    }
}
