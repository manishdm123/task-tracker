import SwiftUI
import TrackerCore

/// One subtask in the detail pane. Clicking the row selects it; the box toggles completion.
struct SubtaskSnapshot: Identifiable {
    let id: UUID
    let title: String
    let isCompleted: Bool
    /// Label of the subtask's own schedule; nil when it has none.
    let scheduleText: String?
    let isLate: Bool
}

struct SubtaskRow: View {
    @Environment(AppModel.self) private var model
    let sub: SubtaskSnapshot
    let onSelect: (UUID) -> Void
    @State private var pendingOpenChildren: Int?

    /// The live task, looked up only for actions; nil once it is deleted.
    private func liveTask() -> TaskItem? {
        do {
            guard let t = try model.service.task(id: sub.id), !t.isGone else { return nil }
            return t
        } catch {
            model.lastError = String(describing: error)
            return nil
        }
    }

    var body: some View {
        let done = sub.isCompleted
        HStack(spacing: 10) {
            Button {
                if let t = liveTask() { model.toggleCompletion(of: t) { pendingOpenChildren = $0 } }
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

            Text(sub.title)
                .foregroundStyle(done ? Theme.muted : Theme.text)
                .strikethrough(done)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let text = sub.scheduleText {
                Text(text)
                    .font(.callout)
                    .foregroundStyle(!done && sub.isLate ? Theme.late : Theme.muted)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: Theme.rowRadius).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: Theme.rowRadius).strokeBorder(Theme.line))
        .contentShape(Rectangle())
        .onTapGesture { onSelect(sub.id) }
        .accessibilityAddTraits(.isButton)
        .confirmationDialog(
            "Complete \(pendingOpenChildren ?? 0) open \((pendingOpenChildren ?? 0) == 1 ? "subtask" : "subtasks") too?",
            isPresented: Binding(get: { pendingOpenChildren != nil },
                                 set: { if !$0 { pendingOpenChildren = nil } }),
            titleVisibility: .visible
        ) {
            Button("Complete all") {
                if let t = liveTask() {
                    model.perform { try model.service.complete(t, includeOpenChildren: true) }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
