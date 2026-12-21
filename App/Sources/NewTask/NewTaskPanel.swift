import SwiftUI
import TrackerCore

/// The one place to add a task (spec 9.2).
struct NewTaskPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// Open project when the sidebar shows one.
    let presetProject: UUID?
    /// Currently selected task, offered as "Inside".
    let presetParent: UUID?

    @State private var title = ""
    @State private var notes = ""
    @State private var manualWhen: Schedule?
    @State private var projects: [Project] = []
    @State private var project: Project?
    @State private var parent: TaskItem?
    @State private var nestable: [(id: UUID, title: String, depth: Int)] = []
    @State private var showWhen = false
    @State private var saveError: String?
    @FocusState private var titleFocused: Bool

    private var parsed: QuickEntry {
        parseQuickEntry(title, today: model.today, calendar: model.calendar)
    }
    private var when: Schedule { manualWhen ?? parsed.schedule ?? (parent != nil ? Schedule.none : Schedule.someday) }
    private var finalTitle: String {
        (manualWhen == nil && parsed.schedule != nil ? parsed.title : title).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New task").font(.headline).foregroundStyle(Theme.muted)
            TextField("What needs doing?", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))
                .focused($titleFocused)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: Theme.rowRadius).fill(Theme.bg))
                .overlay(RoundedRectangle(cornerRadius: Theme.rowRadius)
                    .strokeBorder(titleFocused ? Theme.accent.opacity(0.6) : Theme.line))
            TextEditor(text: $notes)
                .font(.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 90)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: Theme.rowRadius).fill(Theme.bg))
                .overlay(alignment: .topLeading) {
                    if notes.isEmpty {
                        Text("Notes (Markdown)").foregroundStyle(Theme.muted)
                            .padding(.horizontal, 13).padding(.vertical, 8).allowsHitTesting(false)
                    }
                }
            chips
            if let saveError {
                Text(saveError).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Text(finalTitle.isEmpty ? "Type a title to add the task" : "⌘↩ save · esc cancel")
                    .font(.caption).foregroundStyle(Theme.muted)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add task") { save() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(finalTitle.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 480)
        .background(Theme.sidebar)
        .defaultFocus($titleFocused, true)
        .task {
            load()
            // Focus after the sheet is on screen; setting it in onAppear can be ignored.
            titleFocused = true
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            chip(icon: "calendar", text: whenLabel, active: true) { showWhen = true }
                .popover(isPresented: $showWhen, arrowEdge: .bottom) {
                    WhenPicker(current: when, hasParent: parent != nil) { manualWhen = $0; showWhen = false }
                }
            if let parent {
                chip(icon: "folder", text: parent.project?.name ?? "General", active: false) {}
                    .disabled(true)
                HStack(spacing: 4) {
                    chip(icon: "arrow.turn.down.right", text: "Inside: \(parent.title)", active: true) {}
                    Button { self.parent = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                    }.buttonStyle(.plain)
                }
            } else {
                Menu {
                    ForEach(projects, id: \.id) { p in
                        Button(p.name) { project = p }
                    }
                } label: {
                    chipLabel(icon: "folder", text: project?.name ?? "General", active: true)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                subtaskMenu
            }
            Spacer(minLength: 0)
        }
    }

    private var subtaskMenu: some View {
        Menu {
            if nestable.isEmpty {
                Button("No open tasks in \(project?.name ?? "General")") {}.disabled(true)
            }
            ForEach(nestable, id: \.id) { row in
                Button(menuTitle(row)) {
                    do {
                        if let t = try model.service.task(id: row.id), !t.isGone { parent = t }
                    } catch {
                        model.lastError = String(describing: error)
                    }
                }
            }
        } label: {
            chipLabel(icon: "arrow.turn.down.right", text: "Add subtask", active: false)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .task(id: NestableKey(project: project?.id, revision: model.revision)) { loadNestable() }
    }

    private struct NestableKey: Hashable { let project: UUID?; let revision: Int }

    private func menuTitle(_ row: (id: UUID, title: String, depth: Int)) -> String {
        let t = row.title.count > 40 ? String(row.title.prefix(40)) + "…" : row.title
        return String(repeating: "↳ ", count: row.depth) + t
    }

    private func loadNestable() {
        guard let project else { nestable = []; return }
        nestable = model.service.nestableTasks(in: project).map { ($0.task.id, $0.task.title, $0.depth) }
    }

    private func chip(icon: String, text: String, active: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) { chipLabel(icon: icon, text: text, active: active) }
            .buttonStyle(.plain)
    }

    private func chipLabel(icon: String, text: String, active: Bool) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .foregroundStyle(active ? Theme.accent : Theme.muted)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(active ? Theme.accentSoft : Theme.line.opacity(0.5)))
    }

    private var whenLabel: String {
        model.text(for: scheduleLabelParts(when, today: model.today, calendar: model.calendar), named: true)
    }

    private func load() {
        do {
            projects = try model.service.projects()
            // Offer "Inside" only for an open task; completed or archived ones cannot take subtasks.
            if let id = presetParent, try model.service.canNest(under: id) {
                parent = try model.service.task(id: id)
            }
            project = projects.first { $0.id == presetProject } ?? projects.first { $0.isDefault }
        } catch {
            model.lastError = String(describing: error)
        }
    }

    private func save() {
        let text = finalTitle
        guard !text.isEmpty else { return }
        let body = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try model.service.createTask(title: text, schedule: when, project: project,
                                         parent: parent, firstNote: body.isEmpty ? nil : body)
            model.revision += 1
            dismiss()
        } catch {
            saveError = "Could not save: \(error)"
        }
    }
}
