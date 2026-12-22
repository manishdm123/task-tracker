import Foundation

/// The tasks selected in a list, with the anchor that ⇧-click extends from.
public struct TaskSelection: Equatable, Sendable {
    public private(set) var ids: Set<UUID> = []
    public private(set) var anchor: UUID?

    public init() {}

    /// The id when exactly one task is selected.
    public var single: UUID? { ids.count == 1 ? ids.first : nil }

    /// True when the bulk actions apply.
    public var isMultiple: Bool { ids.count > 1 }

    /// A tap on a row. `order` holds the open tasks on screen; any other task, such as
    /// a completed one, is only ever selected alone.
    public mutating func tap(_ id: UUID, in order: [UUID], command: Bool, shift: Bool) {
        guard order.contains(id), command || shift else { return click(id) }
        if command {
            // A completed task selected alone must not join the multi-selection.
            prune(keeping: Set(order))
            toggle(id)
        } else {
            extend(to: id, in: order)
        }
    }

    public mutating func click(_ id: UUID) {
        ids = [id]
        anchor = id
    }

    /// ⌘-click.
    public mutating func toggle(_ id: UUID) {
        ids.formSymmetricDifference([id])
        anchor = id
    }

    /// ⇧-click: the ids from the anchor to `id` in `order` replace the selection.
    public mutating func extend(to id: UUID, in order: [UUID]) {
        guard let anchor, let from = order.firstIndex(of: anchor),
              let to = order.firstIndex(of: id) else { return click(id) }
        ids = Set(order[min(from, to)...max(from, to)])
    }

    public mutating func selectAll(_ order: [UUID]) {
        ids = Set(order)
        // A later ⇧-click needs an anchor to extend from.
        if anchor.map(order.contains) != true { anchor = order.first }
    }

    public mutating func clear() {
        ids = []
        anchor = nil
    }

    /// After a list reload: a multi-selection keeps only the open tasks on screen.
    /// A single selection stays, because the detail pane also shows completed tasks
    /// and subtasks that are not in the list.
    public mutating func listReloaded(visible: [UUID]) {
        if isMultiple { prune(keeping: Set(visible)) }
    }

    /// Drops tasks that are about to be deleted.
    public mutating func remove(_ gone: Set<UUID>) {
        prune(keeping: ids.union(anchor.map { [$0] } ?? []).subtracting(gone))
    }

    /// Drops ids that are no longer on screen.
    public mutating func prune(keeping visible: Set<UUID>) {
        ids.formIntersection(visible)
        if let anchor, !visible.contains(anchor) { self.anchor = nil }
    }
}
