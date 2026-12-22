import SwiftUI
import TrackerCore
import UniformTypeIdentifiers

extension UTType {
    /// Declared under `UTExportedTypeDeclarations` in `project.yml`.
    static let taskIDs = UTType(exportedAs: "com.personal.tasktracker.task-ids")
}

/// The tasks a drag carries: ids only, in on-screen order. The drop looks the tasks up.
struct TaskDrag: Codable, Transferable {
    let ids: [UUID]

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .taskIDs)
    }
}

extension AppModel {
    /// Reschedules the dropped tasks to what `view` stands for today. Returns false when
    /// the view takes no drops or none of the tasks is open any more.
    func drop(_ drags: [TaskDrag], on view: TimeView) -> Bool {
        guard let schedule = view.dropSchedule(today: today, calendar: calendar) else { return false }
        let tasks = openTasks(in: drags)
        return !tasks.isEmpty && perform { try service.bulkReschedule(tasks, to: schedule) }
    }

    /// Moves the dropped tasks to an open project. Returns false when the project is no
    /// longer open or none of the tasks is.
    func drop(_ drags: [TaskDrag], onProject id: UUID) -> Bool {
        let tasks = openTasks(in: drags)
        guard !tasks.isEmpty else { return false }
        var found = false
        let saved = perform {
            guard let p = try service.projects().first(where: { $0.id == id }) else { return }
            found = true
            try service.bulkMove(tasks, to: p)
        }
        return saved && found
    }

    private func openTasks(in drags: [TaskDrag]) -> [TaskItem] {
        tasks(drags.flatMap(\.ids)).filter { !$0.isCompleted && !$0.archived }
    }
}

/// What follows the pointer: the title, or "3 tasks".
struct TaskDragPreview: View {
    let title: String

    var body: some View {
        Text(title)
            .lineLimit(1)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: 260)
            .fixedSize()
            .background(RoundedRectangle(cornerRadius: Theme.rowRadius).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: Theme.rowRadius).strokeBorder(Theme.accent.opacity(0.4)))
    }
}

extension View {
    /// Makes a sidebar row accept dragged tasks, with a highlight while they are over it.
    func taskDropTarget(_ row: SidebarSelection, onDrop: @escaping ([TaskDrag]) -> Bool) -> some View {
        modifier(TaskDropTarget(row: row, onDrop: onDrop))
    }

    /// Runs when a drag that started on this view ends, dropped or not, and while its
    /// pointer is right of this view's leading edge, so not over the sidebar.
    /// Before macOS 26 SwiftUI does not report this, and nothing runs.
    @ViewBuilder func onDragOutsideSidebar(_ action: @escaping () -> Void) -> some View {
        if #available(macOS 26.0, *) {
            onDragSessionUpdated { session in
                if case .ended = session.phase { action() } else if session.location.x > 0 { action() }
            }
        } else {
            self
        }
    }
}

private struct TaskDropTarget: ViewModifier {
    @Environment(AppModel.self) private var model
    let row: SidebarSelection
    let onDrop: ([TaskDrag]) -> Bool

    func body(content: Content) -> some View {
        content
            .background {
                // Opaque, so it also shows on top of the fill of the selected row.
                if model.dropTarget == row {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Theme.accentSoft)
                        .strokeBorder(Theme.accent, lineWidth: 2)
                        .padding(.horizontal, -6)
                        .padding(.vertical, -8)
                }
            }
            .contentShape(Rectangle())
            .dropDestination(for: TaskDrag.self) { drags, _ in
                model.dropTarget = nil
                return onDrop(drags)
            } isTargeted: {
                // One shared value: `false` does not always arrive when the drag moves on,
                // so the next target must replace this one.
                if $0 {
                    model.dropTarget = row
                } else if model.dropTarget == row {
                    model.dropTarget = nil
                }
            }
    }
}
