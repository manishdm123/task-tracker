import SwiftUI
import TrackerCore

struct NewProjectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onCreated: (UUID) -> Void

    private static let symbols = [
        "folder", "house", "hammer", "chevron.left.forwardslash.chevron.right",
        "figure.run", "book", "briefcase", "cart", "heart", "star",
    ]

    @State private var name = ""
    @State private var icon = "folder"
    @State private var colorHex = Theme.projectColors[0]
    @State private var hasDeadline = false
    @State private var deadline = Date(timeIntervalSinceReferenceDate: 0)

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New project").font(.title2.bold())
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(create)
            VStack(alignment: .leading, spacing: 6) {
                Text("Icon").font(.caption).foregroundStyle(Theme.muted)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(34)), count: 5), alignment: .leading) {
                    ForEach(Self.symbols, id: \.self) { sym in
                        Button { icon = sym } label: {
                            Image(systemName: sym)
                                .frame(width: 30, height: 30)
                                .background(RoundedRectangle(cornerRadius: 8)
                                    .fill(icon == sym ? Theme.accentSoft : .clear))
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(icon == sym ? Theme.accent : Theme.line))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(sym)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Colour").font(.caption).foregroundStyle(Theme.muted)
                HStack(spacing: 10) {
                    ForEach(Theme.projectColors, id: \.self) { hex in
                        Button { colorHex = hex } label: {
                            Circle().fill(Color(hex: hex)).frame(width: 22, height: 22)
                                .overlay(Circle().strokeBorder(Theme.text, lineWidth: colorHex == hex ? 2 : 0)
                                    .padding(-3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hex)
                    }
                }
            }
            HStack {
                Toggle("Deadline", isOn: $hasDeadline)
                if hasDeadline {
                    DatePicker("", selection: $deadline, displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.calendar, model.calendar)
                        .environment(\.timeZone, model.calendar.timeZone)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 400)
        .onAppear { deadline = model.today.startDate(in: model.calendar) }
    }

    private func create() {
        guard !trimmed.isEmpty else { return }
        var created: UUID?
        let deadlineDay = hasDeadline ? Day(deadline, calendar: model.calendar) : nil
        let saved = model.perform {
            created = try model.service.createProject(
                name: trimmed, icon: icon, colorHex: colorHex, deadline: deadlineDay).id
        }
        // Keep the sheet open when the save failed.
        guard saved else { return }
        if let created { onCreated(created) }
        dismiss()
    }
}

struct RenameProjectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let projectID: UUID
    @State private var name: String

    init(projectID: UUID, currentName: String) {
        self.projectID = projectID
        _name = State(initialValue: currentName)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Rename project").font(.title2.bold())
            TextField("Name", text: $name)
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
        .frame(width: 340)
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        let saved = model.perform {
            if let p = try model.service.projects().first(where: { $0.id == projectID }) {
                try model.service.renameProject(p, to: trimmed)
            }
        }
        if saved { dismiss() }
    }
}
