import Foundation

/// The tasks selected in a list, with the anchor that ⇧-click extends from.
public struct TaskSelection: Equatable, Sendable {
    public private(set) var ids: Set<UUID> = []
    public private(set) var anchor: UUID?

    public init() {}

    /// The id when exactly one task is selected.
    public var single: UUID? { ids.count == 1 ? ids.first : nil }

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
    }

    public mutating func clear() {
        ids = []
        anchor = nil
    }

    /// Drops ids that are no longer on screen.
    public mutating func prune(keeping visible: Set<UUID>) {
        ids.formIntersection(visible)
        if let anchor, !visible.contains(anchor) { self.anchor = nil }
    }
}
