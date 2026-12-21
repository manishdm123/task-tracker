import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct TaskServiceProjectTests {
    func makeService(now: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws -> (TaskService, ModelContext) {
        let container = try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil)
        let ctx = ModelContext(container)
        let svc = TaskService(context: ctx, clock: FixedClock(now: now), calendar: TrackerCalendar.make(timeZone: TimeZone(identifier: "UTC")!))
        return (svc, ctx)
    }

    func addTask(_ title: String, to p: Project, in ctx: ModelContext, completed: Bool = false) -> TaskItem {
        let t = TaskItem()
        t.title = title
        t.project = p
        if completed { t.completedAt = Date(timeIntervalSince1970: 1_800_000_100) }
        ctx.insert(t)
        return t
    }

    @Test func createsGeneralOnce() throws {
        let (svc, ctx) = try makeService()
        try svc.ensureDefaultProject()
        try svc.ensureDefaultProject()
        let all = try ctx.fetch(FetchDescriptor<Project>())
        #expect(all.count == 1)
        #expect(all[0].name == "General")
        #expect(all[0].isDefault)
    }

    @Test func mergesDuplicateDefaults() throws {
        let (svc, ctx) = try makeService()
        let a = Project(); a.name = "A"; a.isDefault = true; a.createdAt = Date(timeIntervalSince1970: 100)
        let b = Project(); b.name = "B"; b.isDefault = true; b.createdAt = Date(timeIntervalSince1970: 200)
        ctx.insert(a); ctx.insert(b)
        _ = addTask("ta", to: a, in: ctx)
        _ = addTask("tb", to: b, in: ctx)
        try ctx.save()
        let keeper = try svc.ensureDefaultProject()
        #expect(keeper.name == "A")
        #expect((keeper.tasks ?? []).count == 2)
        let defaults = try ctx.fetch(FetchDescriptor<Project>()).filter { $0.isDefault }
        #expect(defaults.count == 1)
    }

    @Test func deleteProjectMovesOpenTasks() throws {
        let (svc, ctx) = try makeService()
        let general = try svc.ensureDefaultProject()
        let p = try svc.createProject(name: "P", icon: "folder", colorHex: "#fff")
        let t = addTask("open", to: p, in: ctx)
        try svc.deleteProject(p)
        #expect(t.project === general)
        let all = try ctx.fetch(FetchDescriptor<Project>())
        #expect(all.count == 1)
    }

    @Test func deleteProjectWithHistoryArchives() throws {
        let (svc, ctx) = try makeService()
        let p = try svc.createProject(name: "P", icon: "folder", colorHex: "#fff")
        _ = addTask("done", to: p, in: ctx, completed: true)
        try svc.deleteProject(p)
        #expect(p.archived)
        #expect(try svc.projects(includeArchived: true).contains { $0 === p })
        #expect(try !svc.projects().contains { $0 === p })
    }

    @Test func deleteCompletedProjectArchives() throws {
        let (svc, _) = try makeService()
        _ = try svc.ensureDefaultProject()
        let p = try svc.createProject(name: "P", icon: "folder", colorHex: "#fff")
        try svc.completeProject(p, openTasks: .complete)
        try svc.deleteProject(p)
        #expect(!p.isDeleted && p.archived)
        #expect(p.earnedXP == 50)
        #expect(try svc.completedProjects().contains { $0 === p })
    }

    @Test func openDescendantIDsSkipsCompleted() throws {
        let (svc, _) = try makeService()
        let g = try svc.ensureDefaultProject()
        let root = try svc.createTask(title: "r", schedule: .someday, project: g, parent: nil, firstNote: nil)
        let a = try svc.createTask(title: "a", schedule: .none, project: g, parent: root, firstNote: nil)
        let b = try svc.createTask(title: "b", schedule: .none, project: g, parent: root, firstNote: nil)
        try svc.complete(b)
        #expect(svc.openDescendantIDs(of: root) == [a.id])
    }

    @Test func cannotDeleteDefault() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        #expect(throws: TaskServiceError.cannotDeleteDefault) { try svc.deleteProject(general) }
    }

    @Test func renameProjectPersists() throws {
        let (svc, _) = try makeService()
        let general = try svc.ensureDefaultProject()
        try svc.renameProject(general, to: "Inbox")
        let fetched = try svc.projects()
        #expect(fetched.first(where: { $0.isDefault })?.name == "Inbox")
    }

    @Test func updateProjectNotesSetsTimestamp() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let (svc, _) = try makeService(now: now)
        let p = try svc.createProject(name: "P", icon: "folder", colorHex: "#2fbf71")
        #expect(p.notesUpdatedAt == nil)
        try svc.updateProjectNotes(p, notes: "# Goal")
        #expect(p.notes == "# Goal")
        #expect(p.notesUpdatedAt == now)
    }

    @Test func setProjectDeadlineRoundTrips() throws {
        let (svc, _) = try makeService()
        let p = try svc.createProject(name: "P", icon: "folder", colorHex: "#2fbf71")
        try svc.setProjectDeadline(p, Day(year: 2027, month: 1, day: 31))
        #expect(p.deadlineKey == 20270131)
        try svc.setProjectDeadline(p, nil)
        #expect(p.deadlineKey == nil)
    }
}
