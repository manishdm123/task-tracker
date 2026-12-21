import SwiftUI
import TrackerCore

/// One subtask in the detail pane. Clicking the row selects it; the box toggles completion.
struct SubtaskRow: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    let onSelect: (UUID) -> Void
    @State private var pendingOpenChildren: Int?

    var body: some View {
        if task.isGone {
            EmptyView()
        } else {
            content
        }
    }

    @ViewBuilder private var content: some View {
        let done = task.isCompleted
        let hasOwnSchedule = task.schedule != Schedule.none
        HStack(spacing: 10) {
            Button {
                model.toggleCompletion(of: task) { pendingOpenChildren = $0 }
            } label: {
                RoundedRectangle(cornerRadius: Theme.checkboxRadius)
                    .strokeBorder(done ? Theme.success : Theme.muted, lineWidth: 1.5)
                    .background(RoundedRectangle(cornerRadius: Theme.checkboxRadius)
                        .fill(done ? Theme.success : .clear))
                    .frame(width: 16, height: 16)
                    .overlay {
                        if done {
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(-4)
            .accessibilityLabel(done ? "Mark as not done" : "Mark as done")

            Text(task.title)
                .foregroundStyle(done ? Theme.muted : Theme.text)
                .strikethrough(done)
                .lineLimit(1)
            Spacer(minLength: 8)
            if hasOwnSchedule {
                Text(model.scheduleLabel(for: task))
                    .font(.callout)
                    .foregroundStyle(!done && model.service.isLate(task) ? Theme.late : Theme.muted)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: Theme.rowRadius).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: Theme.rowRadius).strokeBorder(Theme.line))
        .contentShape(Rectangle())
        .onTapGesture { onSelect(task.id) }
        .completeAllConfirmation(for: task, pending: $pendingOpenChildren)
    }
}
