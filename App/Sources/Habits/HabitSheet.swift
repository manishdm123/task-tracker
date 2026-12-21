import SwiftUI
import TrackerCore

/// Create a habit (`habitID == nil`) or edit one. The period is fixed after creation.
struct HabitSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let habitID: UUID?
    var onCreated: (UUID) -> Void = { _ in }

    static let symbols = [
        "figure.run", "book", "drop", "bed.double", "dumbbell", "leaf",
        "pencil", "music.note", "heart", "brain.head.profile",
    ]

    @State private var name: String
    @State private var icon: String
    @State private var colorHex: String
    @State private var target: Int
    @State private var period: HabitPeriod

    init(habitID: UUID? = nil, name: String = "", icon: String = "figure.run",
         colorHex: String = Theme.projectColors[0], target: Int = 1, period: HabitPeriod = .week,
         onCreated: @escaping (UUID) -> Void = { _ in }) {
        self.habitID = habitID
        self.onCreated = onCreated
        _name = State(initialValue: name)
        _icon = State(initialValue: icon)
        _colorHex = State(initialValue: colorHex)
        _target = State(initialValue: target)
        _period = State(initialValue: period)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var unit: String {
        switch period { case .day: "day"; case .week: "week"; case .month: "month" }
    }

    private var appliesFrom: String {
        switch period { case .day: "Applies from tomorrow"; case .week: "Applies from next week"
        case .month: "Applies from next month" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(habitID == nil ? "New habit" : "Edit habit").font(.title2.bold())
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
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
            if habitID == nil {
                Picker("Period", selection: $period) {
                    Text("Day").tag(HabitPeriod.day)
                    Text("Week").tag(HabitPeriod.week)
                    Text("Month").tag(HabitPeriod.month)
                }
                .pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 4) {
                Stepper(value: $target, in: 1...20) {
                    Text("\(target) per \(unit)")
                }
                if habitID != nil {
                    // A new target never changes the current period (spec 12.2: no action subtracts XP).
                    Text(appliesFrom).font(.caption).foregroundStyle(Theme.muted)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(habitID == nil ? "Create" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 400)
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        var created: UUID?
        let saved = model.perform {
            if let habitID {
                guard let h = try model.habits.habits(includeArchived: true).first(where: { $0.id == habitID })
                else { return }
                try model.habits.updateHabit(h, name: trimmed, icon: icon, colorHex: colorHex, target: target)
            } else {
                created = try model.habits.createHabit(
                    name: trimmed, icon: icon, colorHex: colorHex, target: target, period: period).id
            }
        }
        // Keep the sheet open when the save failed.
        guard saved else { return }
        if let created { onCreated(created) }
        dismiss()
    }
}
