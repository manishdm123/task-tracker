import SwiftUI
import TrackerCore

/// The tasks that a dialog or popover acts on, fixed when it opens, so a later change of the
/// selection cannot add to them. They stay after it closes, so its text does not change then.
struct TaskRequest {
    private(set) var ids: [UUID] = []
    /// The title of the first task, copied so that a deleted task is never read for it.
    private(set) var firstTitle = ""
    /// Open subtasks outside `ids`, for the Complete dialog.
    private(set) var openSubtasks = 0
    var isPresented = false

    mutating func open(for tasks: [TaskItem], openSubtasks: Int = 0) {
        guard let first = tasks.first else { return }
        ids = tasks.map(\.id)
        firstTitle = first.title
        self.openSubtasks = openSubtasks
        isPresented = true
    }
}

/// Asks once before completing tasks that still have open subtasks (spec 9.3).
struct CompleteAllConfirmation: ViewModifier {
    /// Open subtask count.
    let count: Int
    @Binding var isPresented: Bool
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Complete \(count) open \(count == 1 ? "subtask" : "subtasks") too?",
            isPresented: $isPresented,
            titleVisibility: .visible
        ) {
            Button("Complete all", action: onConfirm)
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct CompleteAllForTask: ViewModifier {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    /// Open subtask count while the dialog is showing; nil otherwise.
    @Binding var pending: Int?

    func body(content: Content) -> some View {
        content.modifier(CompleteAllConfirmation(
            count: pending ?? 0,
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
        ) {
            model.complete(task, includeOpenChildren: true)
        })
    }
}

/// Asks once, then deletes the tasks with their open subtasks.
struct DeleteConfirmation: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var request: TaskRequest
    /// Called before the delete with the ids of the tasks and all their descendants.
    let onDeleted: (Set<UUID>) -> Void

    private var title: String {
        request.ids.count == 1 ? "Delete “\(request.firstTitle)”?" : "Delete \(request.ids.count) tasks?"
    }

    func body(content: Content) -> some View {
        content.confirmationDialog(title, isPresented: $request.isPresented, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                let doomed = model.tasks(request.ids)
                onDeleted(doomed.reduce(into: Set(doomed.map(\.id))) {
                    $0.formUnion(model.service.descendantIDs(of: $1))
                })
                model.perform { try model.service.bulkDelete(doomed) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Open subtasks are deleted too. This cannot be undone.")
        }
    }
}

/// The multi-selection that a row is part of.
struct SelectedTasks {
    let count: Int
    /// The live tasks, in on-screen order; looked up only for actions.
    let tasks: () -> [TaskItem]
}

/// The projects as menu items, shared by the context menu and the selection bar.
struct ProjectChoiceButtons: View {
    @Environment(AppModel.self) private var model
    let onPick: (UUID) -> Void

    var body: some View {
        ForEach(model.projectChoices, id: \.id) { choice in
            Button(choice.name) { onPick(choice.id) }
        }
    }
}

/// Context menu for open tasks: Reschedule, Move to project, Rename, Delete.
/// On a row of a multi-selection it acts on the whole selection, without Rename.
struct TaskContextActions: ViewModifier {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    let selected: SelectedTasks?
    /// Called before the delete with the ids of the task and its descendants.
    let onDeleted: (Set<UUID>) -> Void
    @State private var renaming = false
    @State private var deletion = TaskRequest()

    func body(content: Content) -> some View {
        content
            .contextMenu {
                if !task.isCompleted {
                    Menu("Reschedule") {
                        ForEach(model.quickScheduleChoices().filter { $0.label != "Next month" }, id: \.label) { choice in
                            Button(choice.label) {
                                model.perform { try model.service.bulkReschedule(targets(), to: choice.schedule) }
                            }
                        }
                    }
                    Menu("Move to project") {
                        ProjectChoiceButtons { move(to: $0) }
                    }
                    if selected == nil {
                        Button("Rename…") { renaming = true }
                    }
                    Divider()
                    Button("Delete…", role: .destructive) { deletion.open(for: targets()) }
                }
            }
            .sheet(isPresented: $renaming) { RenameTaskSheet(task: task) }
            .modifier(DeleteConfirmation(request: $deletion, onDeleted: onDeleted))
    }

    private func targets() -> [TaskItem] { selected?.tasks() ?? [task] }

    private func move(to id: UUID) {
        model.perform(withProject: id) { p in
            if let selected {
                try model.service.bulkMove(selected.tasks(), to: p)
            } else {
                // Unlike a bulk move, this also lifts a subtask to top level in its own project.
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

extension View {
    func completeAllConfirmation(for task: TaskItem, pending: Binding<Int?>) -> some View {
        modifier(CompleteAllForTask(task: task, pending: pending))
    }

    func taskContextActions(for task: TaskItem, selected: SelectedTasks?,
                            onDeleted: @escaping (Set<UUID>) -> Void) -> some View {
        modifier(TaskContextActions(task: task, selected: selected, onDeleted: onDeleted))
    }
}
