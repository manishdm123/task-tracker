import SwiftUI
import TrackerCore

struct TaskRow: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    var isSelected = false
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

    @ViewBuilder private var content: some View {
        let _ = model.revision
        let late = model.service.isLate(task)
        let children = task.children ?? []
        let noteCount = (task.notes ?? []).count
        HStack(spacing: 12) {
            Button {
                model.toggleCompletion(of: task) { pendingOpenChildren = $0 }
            } label: {
                RoundedRectangle(cornerRadius: Theme.checkboxRadius)
                    .strokeBorder(task.isCompleted ? Theme.success : Theme.muted, lineWidth: 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.checkboxRadius)
                            .fill(task.isCompleted ? Theme.success : .clear))
                    .frame(width: 18, height: 18)
                    .overlay {
                        if task.isCompleted {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    // A plain button only takes clicks on drawn pixels; the clear centre
                    // would pass clicks to the row. Make the whole box (plus margin) hit.
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(-4)
            .accessibilityLabel(task.isCompleted ? "Mark as not done" : "Mark as done")

            Text(task.title)
                .foregroundStyle(task.isCompleted ? Theme.muted : Theme.text)
                .strikethrough(task.isCompleted)
                .lineLimit(1)

            if noteCount > 0 {
                chip("note.text", "\(noteCount)")
            }
            if !children.isEmpty {
                chip("checklist", "\(children.filter(\.isCompleted).count)/\(children.count)")
            }
            Spacer(minLength: 8)
            if model.gamificationEnabled, task.isCompleted, task.earnedXP > 0 {
                Text(task.earnedXP >= 15 ? "+\(task.earnedXP) rescued" : "+\(task.earnedXP)")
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
        .completeAllConfirmation(for: task, pending: $pendingOpenChildren)
        .taskContextActions(for: task, onDeleted: onDeleted)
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
