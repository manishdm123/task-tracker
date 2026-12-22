import SwiftUI
import MarkdownUI
import TrackerCore

private struct ProjectSnapshot {
    var name = ""
    var icon = "folder"
    var colorHex = "#958f86"
    var notes = ""
    var notesUpdatedAt: Date?
    var deadline: Day?
    var isDefault = false
    var completedAt: Date?
    var done = 0
    var total = 0
    var sections: [(ProjectSection, [TaskItem])] = []
    var completed: [(Day, [TaskItem])] = []
    var completedTotal = 0
}

struct ProjectView: View {
    @Environment(AppModel.self) private var model
    let id: UUID
    @Binding var selection: TaskSelection
    @State private var snap: ProjectSnapshot?
    @State private var editingNotes = false
    @State private var draft = ""
    @State private var showAllCompleted = false
    @State private var completing: CompletingProject?
    @FocusState private var notesFocused: Bool
    @FocusState private var listFocused: Bool

    private static let completedLimit = 10

    var body: some View {
        ScrollView {
            if let snap {
                VStack(alignment: .leading, spacing: 14) {
                    header(snap)
                    notesCard(snap)
                    ForEach(snap.sections, id: \.0) { section, tasks in
                        sectionHeader(section, count: tasks.count)
                        ForEach(tasks, id: \.id) { task in
                            TaskTree(task: task, selection: selection, order: visibleIDs,
                                     onTap: tap, onDeleted: prune)
                        }
                    }
                    completedSection(snap)
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("Project not found").foregroundStyle(Theme.muted).padding(28)
            }
        }
        .contentMargins(.bottom, 86, for: .scrollContent)
        .multiSelect($selection, order: visibleIDs, focus: $listFocused, onDeleted: prune)
        .background(Theme.bg)
        .task(id: LoadKey(id: id, revision: model.revision, all: showAllCompleted)) { load() }
        .completeProjectFlow(item: $completing)
        .onChange(of: id) { editingNotes = false; showAllCompleted = false }
    }

    private struct LoadKey: Hashable { let id: UUID; let revision: Int; let all: Bool }

    // MARK: Header

    private func header(_ s: ProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // The button moves below the title when both do not fit on one line.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    titleRow(s)
                    Spacer()
                    projectButton(s)
                }
                VStack(alignment: .leading, spacing: 10) {
                    titleRow(s)
                    projectButton(s)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                pill("\(s.done) of \(s.total) done", color: Theme.muted)
                if let at = s.completedAt {
                    pill("Completed \(model.format(at) { $0.day().month(.abbreviated).year() })",
                         color: Theme.success)
                }
                if let d = s.deadline {
                    pill("Deadline \(model.format(d.startDate(in: model.calendar)) { $0.day().month(.abbreviated) })",
                         color: Theme.accent)
                }
            }
        }
    }

    private func titleRow(_ s: ProjectSnapshot) -> some View {
        HStack(spacing: 14) {
            ProgressPie(fraction: s.total == 0 ? 0 : Double(s.done) / Double(s.total),
                        color: Color(hex: s.colorHex))
                .frame(width: 44, height: 44)
            Image(systemName: s.icon)
                .font(.system(size: 22))
                .foregroundStyle(Color(hex: s.colorHex))
            Text(s.name)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.text)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
    }

    @ViewBuilder
    private func projectButton(_ s: ProjectSnapshot) -> some View {
        if s.completedAt != nil {
            Button("Reopen") { reopen() }
                .buttonStyle(.bordered)
        } else if !s.isDefault {
            Button("Complete project") { completing = model.completingProject(id: id) }
                .buttonStyle(.bordered)
        }
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    // MARK: Notes card

    private func notesCard(_ s: ProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Project notes").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                if let at = s.notesUpdatedAt, !editingNotes {
                    Text("edited \(model.format(at) { $0.day().month(.abbreviated) })")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                if editingNotes {
                    Button("Cancel") { editingNotes = false }
                    Button("Save") { saveNotes() }
                        .keyboardShortcut(notesFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                } else {
                    Button("Edit") { draft = s.notes; editingNotes = true; notesFocused = true }
                }
            }
            .buttonStyle(.borderless)
            .font(.callout)
            if editingNotes {
                TextEditor(text: $draft)
                    .focused($notesFocused)
                    .font(.body.monospaced())
                    .frame(minHeight: 120)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg))
            } else if s.notes.isEmpty {
                Text("No notes yet. Add the goal, budget, contacts or links.")
                    .foregroundStyle(Theme.muted)
            } else {
                Markdown(s.notes).markdownTheme(.basic)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.line))
    }

    // MARK: Sections

    private func title(_ s: ProjectSection) -> String {
        switch s {
        case .late: "Late"
        case .today: "Today"
        case .thisWeek: "This week"
        case .thisMonth: "This month"
        case .later: "Later"
        case .someday: "Someday"
        }
    }

    private func sectionHeader(_ s: ProjectSection, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title(s).uppercased())
            Text("\(count)").foregroundStyle(Theme.muted)
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(s == .late ? Theme.late : Theme.muted)
        .padding(.top, 10)
    }

    private func completedSection(_ s: ProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !s.completed.isEmpty {
                Text("COMPLETED")
                    .font(.caption.weight(.bold)).foregroundStyle(Theme.muted)
                    .padding(.top, 10)
                ForEach(s.completed, id: \.0) { day, tasks in
                    Text(dayLabel(day)).font(.caption).foregroundStyle(Theme.muted).padding(.top, 4)
                    ForEach(tasks, id: \.id) { task in
                        VStack(alignment: .leading, spacing: 3) {
                            TaskRow(task: task, isSelected: selection.ids.contains(task.id))
                                .onTapGesture { tap(task.id) }
                            if !task.isGone, let marks = marks(task) {
                                Text(marks).font(.caption).foregroundStyle(Theme.muted).padding(.leading, 14)
                            }
                        }
                    }
                }
                if !showAllCompleted && s.completedTotal > Self.completedLimit {
                    Button("Show all (\(s.completedTotal))") { showAllCompleted = true }
                        .buttonStyle(.borderless).font(.callout)
                }
            }
        }
    }

    private func marks(_ t: TaskItem) -> String? {
        var parts: [String] = []
        if t.rescued { parts.append("rescued") }
        if let raw = t.completedByRaw, case .agent(let name) = Author(raw: raw) { parts.append("via \(name)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func dayLabel(_ d: Day) -> String {
        if d == model.today { return "Today" }
        if d == model.today.adding(days: -1, calendar: model.calendar) { return "Yesterday" }
        return model.format(d.startDate(in: model.calendar)) { $0.day().month(.wide) }
    }

    // MARK: Selection

    /// The tasks a multi-selection can hold: the open rows, nested subtasks included.
    private func visibleIDs() -> [UUID] { openIDs(snap?.sections ?? []) }

    private func openIDs(_ sections: [(ProjectSection, [TaskItem])]) -> [UUID] {
        model.service.openIDsInDrawnOrder(sections.flatMap(\.1), held: model.recentlyCompleted)
    }

    private func tap(_ id: UUID) {
        handleTap(id, order: visibleIDs(), selection: &selection)
        listFocused = true
    }

    // MARK: Data

    private func load() {
        do {
            let candidates = try model.service.projects(includeArchived: true)
                + model.service.completedProjects()
            guard let p = candidates.first(where: { $0.id == id }) else {
                snap = nil
                selection.listReloaded(visible: [])
                return
            }
            let progress = model.service.progress(for: p)
            let held = model.recentlyCompleted
            // Rows completed in the last ~1 s stay in their open section until the delayed reload.
            func settled(_ history: [(Day, [TaskItem])]) -> [(Day, [TaskItem])] {
                history.map { ($0.0, $0.1.filter { !held.contains($0.id) }) }.filter { !$0.1.isEmpty }
            }
            let all = settled(model.service.completedHistory(for: p))
            let shown = showAllCompleted
                ? all : settled(model.service.completedHistory(for: p, limit: Self.completedLimit))
            // Carry held rows over only within this project (not after switching projects).
            let oldSections = (snap?.sections ?? []).map { section, tasks in
                (section, tasks.filter { !$0.isGone && $0.project?.id == p.id })
            }
            var sections = model.service.sections(for: p).map { section, tasks in
                let old = oldSections.first { $0.0 == section }?.1 ?? []
                return (section, keepingRecentlyCompleted(old: old, new: tasks, held: held))
            }
            for (section, old) in oldSections where !sections.contains(where: { $0.0 == section }) {
                let kept = keepingRecentlyCompleted(old: old, new: [], held: held)
                if !kept.isEmpty { sections.append((section, kept)) }
            }
            sections.sort { $0.0.rawValue < $1.0.rawValue }
            let leaving = completedRowsLeave(old: oldSections.flatMap(\.1), new: sections.flatMap(\.1))
            let next = ProjectSnapshot(
                name: p.name, icon: p.icon, colorHex: p.colorHex, notes: p.notes,
                notesUpdatedAt: p.notesUpdatedAt, deadline: p.deadlineKey.flatMap(Day.init(key:)),
                isDefault: p.isDefault, completedAt: p.completedAt,
                done: progress.done, total: progress.total,
                sections: sections, completed: shown,
                completedTotal: all.reduce(0) { $0 + $1.1.count })
            withAnimation(leaving ? .easeInOut(duration: 0.35) : nil) { snap = next }
            selection.listReloaded(visible: openIDs(sections))
        } catch {
            model.lastError = String(describing: error)
        }
    }

    /// Drops deleted tasks (and subtasks) from the snapshot and selection before the delete.
    private func prune(_ ids: Set<UUID>) {
        selection.remove(ids)
        guard var s = snap else { return }
        s.sections = s.sections.map { ($0.0, $0.1.filter { !ids.contains($0.id) }) }
            .filter { !$0.1.isEmpty }
        s.completed = s.completed.map { ($0.0, $0.1.filter { !ids.contains($0.id) }) }
            .filter { !$0.1.isEmpty }
        snap = s
    }

    private func reopen() {
        model.perform {
            if let p = try model.service.completedProjects().first(where: { $0.id == id }) {
                try model.service.reopenProject(p)
            }
        }
    }

    private func saveNotes() {
        let saved = model.perform {
            let all = try model.service.projects(includeArchived: true) + model.service.completedProjects()
            if let p = all.first(where: { $0.id == id }) {
                try model.service.updateProjectNotes(p, notes: draft)
            }
        }
        // Keep the editor and draft open when the save failed.
        if saved { editingNotes = false }
    }
}

/// An open task with its open subtasks nested below, indented 30 pt per level.
struct TaskTree: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    let selection: TaskSelection
    /// The open rows of the page in drawn order.
    let order: () -> [UUID]
    let onTap: (UUID) -> Void
    let onDeleted: (Set<UUID>) -> Void

    var body: some View {
        let _ = model.revision
        if task.isGone {
            EmptyView()
        } else {
            tree
        }
    }

    private var tree: some View {
        VStack(alignment: .leading, spacing: 6) {
            TaskRow(task: task, isSelected: selection.ids.contains(task.id),
                    selected: model.selectedTasks(with: task.id, selection: selection, order: order),
                    onDeleted: onDeleted)
                .onTapGesture { onTap(task.id) }
            ForEach(model.service.nestedSubtasks(of: task, held: model.recentlyCompleted), id: \.id) { child in
                TaskTree(task: child, selection: selection, order: order, onTap: onTap, onDeleted: onDeleted)
                    .padding(.leading, 30)
            }
        }
    }
}
