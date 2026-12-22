import SwiftUI
import TrackerCore

struct TaskRow: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    var isSelected = false
    /// Set when the row is part of a multi-selection; its context menu acts on all of it.
    var selected: SelectedTasks?
    /// Called just before the task is deleted, so the list can clear its selection.
    var onDeleted: (Set<UUID>) -> Void = { _ in }
    @State private var pendingOpenChildren: Int?

    var body: some View {
        if task.isGone {
            EmptyView()
        } else {
            content
        }
    }

    /// "+15 rescued" only for a rescued task; any other +15 was completed late.
    private var xpLabel: String {
        guard task.earnedXP >= XPRules.lateOrRescued else { return "+\(task.earnedXP)" }
        return task.rescued ? "+\(task.earnedXP) rescued" : "+\(task.earnedXP) late"
    }

    @ViewBuilder private var content: some View {
        let _ = model.revision
        let late = model.service.isLate(task)
        let children = task.children ?? []
        let noteCount = (task.notes ?? []).count
        HStack(spacing: 12) {
            CheckOffBox(done: task.isCompleted, size: 18, xp: task.earnedXP) {
                model.toggleCompletion(of: task) { pendingOpenChildren = $0 }
            }

            Text(task.title)
                .checkOffTitle(done: task.isCompleted)
                .lineLimit(1)

            if noteCount > 0 {
                chip("note.text", "\(noteCount)")
            }
            if !children.isEmpty {
                chip("checklist", "\(children.filter(\.isCompleted).count)/\(children.count)")
            }
            Spacer(minLength: 8)
            if model.gamificationEnabled, task.isCompleted, task.earnedXP > 0 {
                Text(xpLabel)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.success)
            }
            Text(model.scheduleLabel(for: task))
                .font(.callout)
                .foregroundStyle(late ? Theme.late : Theme.muted)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: Theme.rowRadius)
                .fill(isSelected ? Theme.accentSoft : .white))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.rowRadius)
                .strokeBorder(isSelected ? Theme.accent.opacity(0.4) : Theme.line))
        .contentShape(Rectangle())
        .overlay { if !task.isCompleted { dragSource } }
        .completeAllConfirmation(for: task, pending: $pendingOpenChildren)
        .taskContextActions(for: task, selected: selected, onDeleted: onDeleted)
    }

    /// A clear layer over the row, right of the checkbox. The row itself cannot be
    /// draggable only while open: that would rebuild it on completion and stop the
    /// check-off effect. Clicks go through to the row's own gestures.
    private var dragSource: some View {
        let id = task.id
        let selected = selected
        return Color.clear
            .contentShape(Rectangle())
            .draggable(TaskDrag(ids: selected?.tasks().map(\.id) ?? [id])) {
                TaskDragPreview(title: selected.map { "\($0.count) tasks" } ?? task.title)
            }
            .onDragOutsideSidebar { if model.dropTarget != nil { model.dropTarget = nil } }
            .padding(.leading, 38)
            .accessibilityHidden(true)
    }

    private func chip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.caption)
        .foregroundStyle(Theme.muted)
    }
}
