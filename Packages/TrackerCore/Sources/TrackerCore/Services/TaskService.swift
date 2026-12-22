import Foundation
import SwiftData

public enum TaskServiceError: Error, Equatable {
    case cannotDeleteDefault
    case noteLocked
    case invalidParent
    case emptyTitle
    case cannotCompleteDefault
}

@MainActor
public final class TaskService {
    let context: ModelContext
    let clock: Clock
    let calendar: Calendar

    public init(context: ModelContext, clock: Clock, calendar: Calendar) {
        self.context = context
        self.clock = clock
        self.calendar = calendar
    }

    /// Saves, and rolls back on failure so a failed save leaves no dirty state.
    func commit() throws {
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: Projects

    @discardableResult
    public func ensureDefaultProject() throws -> Project {
        let defaults = try context.fetch(FetchDescriptor<Project>()).filter { $0.isDefault }
        guard !defaults.isEmpty else {
            let p = Project()
            p.name = "General"
            p.icon = "tray"
            p.isDefault = true
            p.createdAt = clock.now
            context.insert(p)
            try commit()
            return p
        }
        let sorted = defaults.sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
        let keeper = sorted[0]
        for dup in sorted.dropFirst() {
            for task in dup.tasks ?? [] { task.project = keeper }
            context.delete(dup)
        }
        if sorted.count > 1 { try commit() }
        return keeper
    }

    public func createProject(name: String, icon: String, colorHex: String,
                              deadline: Day? = nil) throws -> Project {
        let all = try context.fetch(FetchDescriptor<Project>())
        let p = Project()
        p.name = name
        p.icon = icon
        p.colorHex = colorHex
        p.createdAt = clock.now
        p.deadlineKey = deadline?.key
        p.sortOrder = (all.map(\.sortOrder).max() ?? 0) + 1
        context.insert(p)
        try commit()
        return p
    }

    public func projects(includeArchived: Bool = false) throws -> [Project] {
        try context.fetch(FetchDescriptor<Project>())
            .filter { includeArchived || !$0.archived }
            .filter { $0.completedAt == nil }
            .sorted {
                if $0.isDefault != $1.isDefault { return $0.isDefault }
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.createdAt < $1.createdAt
            }
    }

    public func renameProject(_ p: Project, to name: String) throws {
        p.name = name
        try commit()
    }

    public func updateProjectNotes(_ p: Project, notes: String) throws {
        p.notes = notes
        p.notesUpdatedAt = clock.now
        try commit()
    }

    public func setProjectDeadline(_ p: Project, _ day: Day?) throws {
        p.deadlineKey = day?.key
        try commit()
    }

    public func deleteProject(_ p: Project) throws {
        if p.isDefault { throw TaskServiceError.cannotDeleteDefault }
        let general = try ensureDefaultProject()
        let tasks = p.tasks ?? []
        let moving = tasks.filter { !$0.isCompleted }
        for t in moving {
            t.project = general
            // A parent that stays behind (completed) must not keep an open child.
            if let parent = t.parent, !moving.contains(where: { $0 === parent }) { t.parent = nil }
        }
        // A completed project keeps its XP and badge count: archive it, never hard-delete.
        if p.completedAt != nil || tasks.contains(where: { $0.isCompleted }) {
            p.archived = true
        } else {
            context.delete(p)
        }
        try commit()
    }
}

public enum OpenTaskChoice {
    case complete
    case move(to: Project)
}

extension TaskService {
    /// Completed projects, newest first.
    public func completedProjects() throws -> [Project] {
        try context.fetch(FetchDescriptor<Project>())
            .filter { $0.completedAt != nil }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    public func completeProject(_ p: Project, openTasks: OpenTaskChoice) throws {
        if p.isDefault { throw TaskServiceError.cannotCompleteDefault }
        let open = (p.tasks ?? []).filter { !$0.isCompleted && !$0.archived }
        switch openTasks {
        case .complete:
            stampComplete(open, by: .owner, includeOpenChildren: false)
        case .move(let target):
            // Roots are open tasks whose parent does not move with them.
            for t in open where !open.contains(where: { $0 === t.parent }) {
                relocate(t, to: target)
            }
        }
        p.completedAt = clock.now
        p.earnedXP = XPRules.project
        try commit()
    }

    public func reopenProject(_ p: Project) throws {
        p.completedAt = nil
        p.earnedXP = 0
        try commit()
    }
}

// MARK: Tasks, queries and notes

extension TaskService {
    private var today: Day { calendar.today(clock) }

    private func allTasks() throws -> [TaskItem] {
        try context.fetch(FetchDescriptor<TaskItem>())
    }

    func descendants(of t: TaskItem) -> [TaskItem] {
        (t.children ?? []).flatMap { [$0] + descendants(of: $0) }
    }

    @discardableResult
    public func createTask(title: String, schedule: Schedule, project: Project?,
                           parent: TaskItem?, firstNote: String?,
                           author: Author = .owner) throws -> TaskItem {
        if let parent, parent.isCompleted || parent.archived { throw TaskServiceError.invalidParent }
        let resolved: Project?
        if let parent {
            resolved = try parent.project ?? ensureDefaultProject()
        } else {
            resolved = try project ?? ensureDefaultProject()
        }
        let siblings = parent.map { $0.children ?? [] }
            ?? (resolved?.tasks ?? []).filter { $0.parent == nil }
        let t = TaskItem()
        t.title = title
        t.schedule = (schedule == .none && parent == nil) ? .someday : schedule
        t.project = resolved
        t.parent = parent
        t.createdAt = clock.now
        t.sortOrder = (siblings.map(\.sortOrder).max() ?? 0) + 1
        context.insert(t)
        if let firstNote, !firstNote.isEmpty {
            makeNote(task: t, body: firstNote, author: author)
        }
        try commit()
        return t
    }

    public func renameTask(_ t: TaskItem, to title: String) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TaskServiceError.emptyTitle }
        t.title = trimmed
        try commit()
    }

    public func task(id: UUID) throws -> TaskItem? {
        var d = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    /// True when a task with this id exists and is open and not archived.
    public func canNest(under id: UUID) throws -> Bool {
        guard let t = try task(id: id) else { return false }
        return !t.isCompleted && !t.archived
    }

    /// Ids of every descendant of `t` (not `t` itself), open or completed.
    public func descendantIDs(of t: TaskItem) -> Set<UUID> {
        Set(descendants(of: t).map(\.id))
    }

    /// Ids of the open (not completed, not archived) descendants of `t`.
    public func openDescendantIDs(of t: TaskItem) -> Set<UUID> {
        Set(descendants(of: t).filter { !$0.isCompleted && !$0.archived }.map(\.id))
    }

    public func openDescendantCount(of t: TaskItem) -> Int {
        descendants(of: t).filter { !$0.isCompleted && !$0.archived }.count
    }

    // MARK: Lateness

    public func effectiveSchedule(_ t: TaskItem) -> Schedule {
        let own = t.schedule
        // No date on a top-level task means Someday; `.none` only follows a parent.
        if own.kind == .none, t.parent == nil { return .someday }
        return Schedule.effective(own: own, parent: t.parent.map(effectiveSchedule))
    }

    public func isLate(_ t: TaskItem) -> Bool {
        effectiveSchedule(t).isLate(today: today, calendar: calendar)
    }

    public func daysLate(_ t: TaskItem) -> Int {
        effectiveSchedule(t).daysLate(today: today, calendar: calendar)
    }

    // MARK: Mutations

    public func complete(_ t: TaskItem, by author: Author = .owner,
                         includeOpenChildren: Bool = false) throws {
        stampComplete([t], by: author, includeOpenChildren: includeOpenChildren)
        try commit()
    }

    /// Completes open tasks and freezes each one's XP. Judges lateness for all of
    /// them before any `completedAt` is set. Tasks already completed or archived
    /// are left alone. Returns the tasks it completed, each once. Does not save.
    @discardableResult
    func stampComplete(_ tasks: [TaskItem], by author: Author,
                       includeOpenChildren: Bool) -> [TaskItem] {
        var targets = tasks
        if includeOpenChildren { targets += tasks.flatMap { descendants(of: $0) } }
        var seen: Set<ObjectIdentifier> = []
        let stamps = targets
            .filter { !$0.isCompleted && !$0.archived && seen.insert(ObjectIdentifier($0)).inserted }
            .map { (task: $0, xp: XPRules.taskXP(isSubtask: $0.parent != nil,
                                                 wasLate: isLate($0), rescued: $0.rescued)) }
        let now = clock.now
        for (x, xp) in stamps {
            x.earnedXP = xp
            x.completedAt = now
            x.completedByRaw = author.raw
        }
        return stamps.map(\.task)
    }

    public func uncomplete(_ t: TaskItem) throws {
        t.completedAt = nil
        t.completedByRaw = nil
        t.earnedXP = 0
        try commit()
    }

    public func reschedule(_ t: TaskItem, to s: Schedule) throws {
        applySchedule(s, to: [t])
        try commit()
    }

    /// Reschedules tasks, marking open late ones as rescued. Judges lateness for
    /// all of them before changing any, because a subtask can inherit its late
    /// parent's date. Does not save.
    func applySchedule(_ s: Schedule, to tasks: [TaskItem]) {
        let late = tasks.filter { !$0.isCompleted && isLate($0) }
        for t in late { t.rescued = true }
        for t in tasks { t.schedule = (s == .none && t.parent == nil) ? .someday : s }
    }

    /// For completed tasks with no stored XP, sets XP from the current rules.
    /// Lateness cannot be known after the fact, so only `rescued` counts.
    /// Returns how many changed; running it again returns 0.
    @discardableResult
    public func backfillEarnedXP() throws -> Int {
        let stale = try allTasks().filter { $0.isCompleted && $0.earnedXP == 0 }
        guard !stale.isEmpty else { return 0 }
        for t in stale {
            t.earnedXP = XPRules.taskXP(isSubtask: t.parent != nil, wasLate: false, rescued: t.rescued)
        }
        try commit()
        return stale.count
    }

    public func move(_ t: TaskItem, to p: Project) throws {
        relocate(t, to: p)
        try commit()
    }

    /// Moves a task and all its descendants to `p`. A subtask becomes top level;
    /// no date then means Someday. Does not save.
    func relocate(_ t: TaskItem, to p: Project) {
        if t.parent != nil {
            t.parent = nil
            if t.schedule == .none { t.schedule = .someday }
        }
        t.project = p
        for d in descendants(of: t) { d.project = p }
    }

    /// One-time on launch: top-level tasks stored as no date become Someday.
    /// Returns how many changed; running it again returns 0.
    @discardableResult
    public func normalizeNoDate() throws -> Int {
        let stale = try allTasks().filter { $0.parent == nil && $0.schedule == .none }
        guard !stale.isEmpty else { return 0 }
        for t in stale { t.schedule = .someday }
        try commit()
        return stale.count
    }

    public func delete(_ t: TaskItem) throws {
        remove(t)
        try commit()
    }

    /// Archives a completed task; deletes an open one with its open descendants.
    /// Does not save.
    func remove(_ t: TaskItem) {
        if t.isCompleted {
            t.archived = true
            // Open children keep their project and become top level.
            for c in t.children ?? [] where !c.isCompleted { c.parent = nil }
        } else {
            let all = descendants(of: t)
            for d in all where d.isCompleted {
                d.archived = true
                d.parent = nil
            }
            for d in all where !d.isCompleted { context.delete(d) }
            context.delete(t)
        }
    }

    // MARK: Queries

    @discardableResult
    private func makeNote(task: TaskItem, body: String, author: Author) -> NoteEntry {
        let e = NoteEntry()
        e.task = task
        e.body = body
        e.createdAt = clock.now
        e.authorRaw = author.raw
        context.insert(e)
        return e
    }

    private func scheduleOrder(_ a: TaskItem, _ b: TaskItem) -> Bool {
        let x = firstDayKey(a), y = firstDayKey(b)
        if x != y { return x < y }
        if a.sortOrder != b.sortOrder { return a.sortOrder < b.sortOrder }
        return a.createdAt < b.createdAt
    }

    private func firstDayKey(_ t: TaskItem) -> Int {
        effectiveSchedule(t).firstDay(calendar: calendar)?.key ?? Int.max
    }

    public func openTasks(in view: TimeView) throws -> [TaskItem] {
        let day = today
        return try allTasks()
            .filter { !$0.isCompleted && !$0.archived }
            .filter { belongs(effectiveSchedule($0), to: view, today: day, calendar: calendar) }
            .sorted(by: scheduleOrder)
    }

    public func upcomingTimeline() throws -> [(UpcomingGroup, [TaskItem])] {
        let day = today
        return upcomingSections(try openTasks(in: .upcoming)) {
            upcomingGroup(for: effectiveSchedule($0), today: day, calendar: calendar)
        }
    }

    public func sections(for p: Project) -> [(ProjectSection, [TaskItem])] {
        let day = today
        let open = (p.tasks ?? []).filter { t in
            guard !t.isCompleted && !t.archived else { return false }
            // Defensive: a child of a closed or foreign parent is shown at top level.
            guard let parent = t.parent else { return true }
            return parent.isCompleted || parent.archived || parent.project !== p
        }
        var groups: [ProjectSection: [TaskItem]] = [:]
        for t in open {
            groups[projectSection(for: effectiveSchedule(t), today: day, calendar: calendar), default: []].append(t)
        }
        return ProjectSection.allCases.compactMap { section in
            guard let items = groups[section], !items.isEmpty else { return nil }
            let sorted = items.sorted(by: scheduleOrder)
            return (section, sorted)
        }
    }

    /// Direct, non-archived children: open ones by sortOrder, then completed ones newest first.
    public func subtasks(of t: TaskItem) -> [TaskItem] {
        let live = (t.children ?? []).filter { !$0.archived }
        let open = live.filter { !$0.isCompleted }.sorted {
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            return $0.createdAt < $1.createdAt
        }
        let done = live.filter(\.isCompleted).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        return open + done
    }

    /// Open, non-archived tasks of a project in tree order, for choosing a parent.
    /// Top-level tasks follow the same rule as `sections(for:)`.
    public func nestableTasks(in p: Project) -> [(task: TaskItem, depth: Int)] {
        let tasks = p.tasks ?? []
        let top = tasks.filter { t in
            guard !t.isCompleted && !t.archived else { return false }
            guard let parent = t.parent else { return true }
            return parent.isCompleted || parent.archived || parent.project !== p
        }
        func order(_ a: TaskItem, _ b: TaskItem) -> Bool {
            if a.sortOrder != b.sortOrder { return a.sortOrder < b.sortOrder }
            return a.createdAt < b.createdAt
        }
        var rows: [(task: TaskItem, depth: Int)] = []
        func walk(_ t: TaskItem, _ depth: Int) {
            rows.append((t, depth))
            for c in (t.children ?? []).filter({ !$0.isCompleted && !$0.archived }).sorted(by: order) {
                walk(c, depth + 1)
            }
        }
        for t in top.sorted(by: order) { walk(t, 0) }
        return rows
    }

    public func completedHistory(for p: Project, limit: Int? = nil) -> [(Day, [TaskItem])] {
        var done = (p.tasks ?? []).filter { $0.completedAt != nil && !$0.archived }
            .sorted { $0.completedAt! > $1.completedAt! }
        if let limit { done = Array(done.prefix(max(0, limit))) }
        var order: [Day] = []
        var groups: [Day: [TaskItem]] = [:]
        for t in done {
            let d = Day(t.completedAt!, calendar: calendar)
            if groups[d] == nil { order.append(d) }
            groups[d, default: []].append(t)
        }
        return order.map { ($0, groups[$0]!) }
    }

    public func lateCount(for p: Project) -> Int {
        (p.tasks ?? []).filter { t in
            guard !t.isCompleted && !t.archived && isLate(t) else { return false }
            // A child that only inherits a late parent counts through the parent.
            if let parent = t.parent, !parent.isCompleted, !parent.archived, isLate(parent) { return false }
            return true
        }.count
    }

    public func progress(for p: Project) -> (done: Int, total: Int) {
        let live = (p.tasks ?? []).filter { !$0.archived }
        return (live.filter(\.isCompleted).count, live.count)
    }

    // MARK: Notes

    @discardableResult
    public func addNote(to t: TaskItem, body: String, author: Author = .owner) throws -> NoteEntry {
        let e = makeNote(task: t, body: body, author: author)
        try commit()
        return e
    }

    public func noteLog(for t: TaskItem) -> [NoteEntry] {
        (t.notes ?? []).sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.id.uuidString > $1.id.uuidString
        }
    }

    public func isEditable(_ e: NoteEntry) -> Bool {
        let cutoff = Day(e.createdAt, calendar: calendar).adding(days: 1, calendar: calendar).startDate(in: calendar)
        return clock.now < cutoff
    }

    public func editNote(_ e: NoteEntry, body: String) throws {
        guard isEditable(e) else { throw TaskServiceError.noteLocked }
        e.body = body
        e.editedAt = clock.now
        try commit()
    }
}
