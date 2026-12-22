import Foundation
import SwiftData

extension TaskItem {
    /// True once the task is deleted or detached; its properties must not be read.
    public var isGone: Bool { isDeleted || modelContext == nil }
}

extension TaskService {
    /// The subtasks a project page draws below `t`: open ones, and those in `held`
    /// (just completed, still shown in place).
    public func nestedSubtasks(of t: TaskItem, held: Set<UUID>) -> [TaskItem] {
        (t.children ?? [])
            .filter { !$0.isGone && !$0.archived && (!$0.isCompleted || held.contains($0.id)) }
            .sorted { $0.sortOrder != $1.sortOrder ? $0.sortOrder < $1.sortOrder : $0.createdAt < $1.createdAt }
    }

    /// Ids of the open tasks a project page draws for `roots`, each task before its
    /// subtasks. A held row is drawn but cannot be multi-selected, so it is left out.
    public func openIDsInDrawnOrder(_ roots: [TaskItem], held: Set<UUID>) -> [UUID] {
        roots.filter { !$0.isGone }.flatMap { t in
            (t.isCompleted ? [] : [t.id])
                + openIDsInDrawnOrder(nestedSubtasks(of: t, held: held), held: held)
        }
    }
}
