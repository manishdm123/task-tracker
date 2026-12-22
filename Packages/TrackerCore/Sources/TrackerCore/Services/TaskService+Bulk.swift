import Foundation
import SwiftData

public struct BulkCompletion: Sendable {
    /// Every task the call completed, subtasks included.
    public let ids: Set<UUID>
    public let xp: Int
}

/// `ids` with `id` moved one place up (`step` -1) or down (+1); nil when it cannot move.
public func steppedOrder(_ ids: [UUID], moving id: UUID, by step: Int) -> [UUID]? {
    guard let index = ids.firstIndex(of: id), ids.indices.contains(index + step) else { return nil }
    var result = ids
    result.swapAt(index, index + step)
    return result
}

// MARK: Bulk actions

/// Each action is one commit: it all succeeds or it all rolls back.
extension TaskService {
    public func bulkReschedule(_ tasks: [TaskItem], to s: Schedule) throws {
        applySchedule(s, to: open(tasks))
        try commit()
    }

    /// Skips tasks already in `p`. A selected subtask of a moving task is not
    /// moved by itself, so it stays nested.
    public func bulkMove(_ tasks: [TaskItem], to p: Project) throws {
        for t in topmost(open(tasks).filter { $0.project !== p }) { relocate(t, to: p) }
        try commit()
    }

    /// Open descendants of `tasks` that are not themselves in `tasks`.
    public func openDescendantsOutside(_ tasks: [TaskItem]) -> Int {
        let selected = open(tasks)
        return selected.reduce(into: Set<UUID>()) { $0.formUnion(openDescendantIDs(of: $1)) }
            .subtracting(selected.map(\.id))
            .count
    }

    public func bulkComplete(_ tasks: [TaskItem], by author: Author = .owner,
                             includeOpenChildren: Bool) throws -> BulkCompletion {
        // Filtered first: a completed task must not bring its open subtasks along.
        let done = stampComplete(open(tasks), by: author, includeOpenChildren: includeOpenChildren)
        let result = BulkCompletion(ids: Set(done.map(\.id)), xp: done.reduce(0) { $0 + $1.earnedXP })
        try commit()
        return result
    }

    public func bulkDelete(_ tasks: [TaskItem]) throws {
        // An open selected ancestor already deletes or archives its descendants.
        let openIDs = Set(open(tasks).map(ObjectIdentifier.init))
        let roots = unique(tasks).filter { !hasAncestor($0, in: openIDs) }
        // Completed ones first: they only detach, so nothing deleted is read later.
        for t in roots where t.isCompleted { remove(t) }
        for t in roots where !t.isCompleted { remove(t) }
        try commit()
    }

    /// Writes `sortOrder` 1…n in the given order. The default project stays first.
    public func reorderProjects(_ ids: [UUID]) throws {
        let all = try context.fetch(FetchDescriptor<Project>()).filter { !$0.isDefault }
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen: Set<UUID> = []
        let ordered = ids.filter { seen.insert($0).inserted }.compactMap { byID[$0] }
        for (index, p) in ordered.enumerated() { p.sortOrder = index + 1 }
        try commit()
    }

    private func unique(_ tasks: [TaskItem]) -> [TaskItem] {
        var seen: Set<ObjectIdentifier> = []
        return tasks.filter { seen.insert(ObjectIdentifier($0)).inserted }
    }

    private func open(_ tasks: [TaskItem]) -> [TaskItem] {
        unique(tasks).filter { !$0.isCompleted && !$0.archived }
    }

    private func topmost(_ tasks: [TaskItem]) -> [TaskItem] {
        let ids = Set(tasks.map(ObjectIdentifier.init))
        return tasks.filter { !hasAncestor($0, in: ids) }
    }

    private func hasAncestor(_ t: TaskItem, in ids: Set<ObjectIdentifier>) -> Bool {
        guard let parent = t.parent else { return false }
        return ids.contains(ObjectIdentifier(parent)) || hasAncestor(parent, in: ids)
    }
}
