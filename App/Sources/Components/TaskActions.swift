import SwiftUI
import TrackerCore

/// Asks once before completing a task that still has open subtasks (spec 9.3).
struct CompleteAllConfirmation: ViewModifier {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    /// Open subtask count while the dialog is showing; nil otherwise.
    @Binding var pending: Int?

    func body(content: Content) -> some View {
        let count = pending ?? 0
        content.confirmationDialog(
            "Complete \(count) open \(count == 1 ? "subtask" : "subtasks") too?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible
        ) {
            Button("Complete all") {
                model.perform { try model.service.complete(task, includeOpenChildren: true) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// Context menu for open tasks: Reschedule, Move to project, Rename, Delete.
struct TaskContextActions: ViewModifier {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    /// Called before the delete with the ids of the task and its descendants.
    let onDeleted: (Set<UUID>) -> Void
    @State private var renaming = false
    @State private var confirmingDelete = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                if !task.isCompleted {
                    Menu("Reschedule") {
                        ForEach(model.quickScheduleChoices().filter { $0.label != "Next month" }, id: \.label) { choice in
                            Button(choice.label) {
                                model.perform { try model.service.reschedule(task, to: choice.schedule) }
                            }
                        }
                    }
                    Menu("Move to project") {
                        ForEach(model.projectChoices, id: \.id) { choice in
                            Button(choice.name) { move(to: choice.id) }
                        }
                    }
                    Button("Rename…") { renaming = true }
                    Divider()
                    Button("Delete…", role: .destructive) { confirmingDelete = true }
                }
            }
            .sheet(isPresented: $renaming) { RenameTaskSheet(task: task) }
            .confirmationDialog("Delete “\(task.title)”?", isPresented: $confirmingDelete,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    onDeleted(model.service.descendantIDs(of: task).union([task.id]))
                    model.perform { try model.service.delete(task) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Open subtasks are deleted too. This cannot be undone.")
            }
    }

    private func move(to id: UUID) {
        model.perform {
            if let p = try model.service.projects().first(where: { $0.id == id }) {
                try model.service.move(task, to: p)
            }
        }
    }
}

struct RenameTaskSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let task: TaskItem
    @State private var title: String

    init(task: TaskItem) {
        self.task = task
        _title = State(initialValue: task.title)
    }

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Rename task").font(.title2.bold())
            TextField("Title", text: $title)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Rename", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 360)
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        if model.perform({ try model.service.renameTask(task, to: trimmed) }) { dismiss() }
    }
}

extension TaskItem {
    /// True once the task is deleted or detached; its properties must not be read.
    var isGone: Bool { isDeleted || modelContext == nil }
}

extension View {
    func completeAllConfirmation(for task: TaskItem, pending: Binding<Int?>) -> some View {
        modifier(CompleteAllConfirmation(task: task, pending: pending))
    }

    func taskContextActions(for task: TaskItem, onDeleted: @escaping (Set<UUID>) -> Void) -> some View {
        modifier(TaskContextActions(task: task, onDeleted: onDeleted))
    }
}
