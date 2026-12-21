import SwiftUI
import SwiftData
import TrackerCore

/// The one place to add a task (spec 9.2).
struct NewTaskPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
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
    @State private var showWhen = false
    @State private var saveError: String?
    @FocusState private var titleFocused: Bool

    private var parsed: QuickEntry {
        parseQuickEntry(title, today: model.today, calendar: model.calendar)
    }
    private var when: Schedule { manualWhen ?? parsed.schedule ?? Schedule.none }
    private var finalTitle: String {
        (parsed.schedule != nil ? parsed.title : title).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New task").font(.headline).foregroundStyle(Theme.muted)
            TextField("What needs doing?", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))
                .focused($titleFocused)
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
                Text("⌘↩ save · esc cancel").font(.caption).foregroundStyle(Theme.muted)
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
        .task { load() }
        .onAppear { titleFocused = true }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            chip(icon: "calendar", text: whenLabel, active: true) { showWhen = true }
                .popover(isPresented: $showWhen, arrowEdge: .bottom) {
                    WhenPicker(current: when) { manualWhen = $0; showWhen = false }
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
            }
            Spacer(minLength: 0)
        }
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
        let cal = model.calendar, today = model.today
        switch when.kind {
        case .none: return "No date"
        case .someday: return "Someday"
        case .date:
            guard let a = when.anchor else { return "No date" }
            if a == today { return "Today" }
            if a == today.adding(days: 1, calendar: cal) { return "Tomorrow" }
            return model.format(a.startDate(in: cal)) { $0.day().month(.abbreviated) }
        case .week:
            return when.anchor == cal.startOfWeek(today).adding(days: 7, calendar: cal)
                ? "Next week" : "This week"
        case .month:
            guard let a = when.anchor else { return "This month" }
            if a == cal.startOfMonth(today) { return "This month" }
            return model.format(a.startDate(in: cal)) { $0.month(.wide) }
        }
    }

    private func load() {
        do {
            projects = try model.service.projects()
            if let id = presetParent {
                var d = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
                d.fetchLimit = 1
                parent = try context.fetch(d).first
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
