import SwiftUI
import SwiftData
import TrackerCore

private struct DetailSnapshot {
    var title: String
    var isCompleted: Bool
    var earnedXP: Int
    var scheduleText: String
    var lateText: String?
    var projectName: String?
    var subtasks: [SubtaskSnapshot]
}

struct TaskDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    let id: UUID
    /// Selects another task (a subtask) in the host.
    var onSelectTask: (UUID) -> Void = { _ in }
    @State private var task: TaskItem?
    @State private var snap: DetailSnapshot?
    @State private var pendingOpenChildren: Int?

    var body: some View {
        ScrollView {
            if let task, let snap, !task.isGone {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        CheckOffBox(done: snap.isCompleted, size: 22, xp: snap.earnedXP) {
                            model.toggleCompletion(of: task) { pendingOpenChildren = $0 }
                        }
                        Text(snap.title)
                            .font(.system(size: 26, weight: .bold))
                            .checkOffTitle(done: snap.isCompleted)
                    }
                    HStack(spacing: 8) {
                        if let late = snap.lateText {
                            pill(late, color: Theme.late)
                        } else if !snap.scheduleText.isEmpty {
                            pill(snap.scheduleText, color: Theme.muted)
                        }
                        if let name = snap.projectName { pill(name, color: Theme.accent) }
                    }
                    subtasksSection(snap)
                    NoteLogView(task: task)
                }
                .completeAllConfirmation(for: task, pending: $pendingOpenChildren)
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("Task not found").foregroundStyle(Theme.muted).padding(28)
            }
        }
        .background(Theme.bg)
        .task(id: LoadKey(id: id, revision: model.revision)) { load() }
    }

    @ViewBuilder private func subtasksSection(_ snap: DetailSnapshot) -> some View {
        let subs = snap.subtasks
        VStack(alignment: .leading, spacing: 6) {
            if !subs.isEmpty {
                HStack(spacing: 6) {
                    Text("SUBTASKS")
                    Text("\(subs.filter(\.isCompleted).count)/\(subs.count)")
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.muted)
                ForEach(subs) { SubtaskRow(sub: $0, onSelect: onSelectTask) }
            }
            if !snap.isCompleted {
                Button { model.showNewTask = true } label: {
                    Label("Add subtask", systemImage: "plus")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private struct LoadKey: Hashable { let id: UUID; let revision: Int }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    private func load() {
        do {
            var d = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
            d.fetchLimit = 1
            guard let t = try context.fetch(d).first, !t.archived else {
                task = nil; snap = nil
                return
            }
            var lateText: String?
            if model.service.isLate(t) {
                let s = model.service.effectiveSchedule(t)
                let n = model.service.daysLate(t)
                if let last = s.lastDay(calendar: model.calendar) {
                    let due = model.format(last.startDate(in: model.calendar)) { $0.day().month(.abbreviated) }
                    lateText = "Was due \(due) · \(n) \(n == 1 ? "day" : "days") late"
                }
            }
            task = t
            snap = DetailSnapshot(
                title: t.title, isCompleted: t.isCompleted, earnedXP: t.earnedXP,
                scheduleText: model.scheduleLabel(for: t), lateText: lateText,
                projectName: t.project?.name,
                subtasks: model.service.subtasks(of: t).map { c in
                    let own = c.schedule != Schedule.none
                    return SubtaskSnapshot(
                        id: c.id, title: c.title, isCompleted: c.isCompleted, earnedXP: c.earnedXP,
                        scheduleText: own ? model.scheduleLabel(for: c) : nil,
                        isLate: model.service.isLate(c))
                })
        } catch {
            model.lastError = String(describing: error)
        }
    }
}
