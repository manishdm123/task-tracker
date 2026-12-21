import SwiftUI
import TrackerCore

struct TaskRow: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    var isSelected = false

    var body: some View {
        let _ = model.revision
        let late = model.service.isLate(task)
        let children = task.children ?? []
        let noteCount = (task.notes ?? []).count
        HStack(spacing: 12) {
            Button {
                model.perform {
                    if task.isCompleted { try model.service.uncomplete(task) }
                    else { try model.service.complete(task) }
                }
            } label: {
                RoundedRectangle(cornerRadius: Theme.checkboxRadius)
                    .strokeBorder(task.isCompleted ? Theme.success : Theme.muted, lineWidth: 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.checkboxRadius)
                            .fill(task.isCompleted ? Theme.success : .clear))
                    .frame(width: 18, height: 18)
                    .overlay {
                        if task.isCompleted {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
            }
            .buttonStyle(.plain)

            Text(task.title)
                .foregroundStyle(task.isCompleted ? Theme.muted : Theme.text)
                .strikethrough(task.isCompleted)
                .lineLimit(1)

            if noteCount > 0 {
                chip("note.text", "\(noteCount)")
            }
            if !children.isEmpty {
                chip("checklist", "\(children.filter(\.isCompleted).count)/\(children.count)")
            }
            Spacer(minLength: 8)
            Text(dateText(late: late))
                .font(.callout)
                .foregroundStyle(late ? Theme.late : Theme.muted)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: Theme.rowRadius)
                .fill(isSelected ? Theme.accentSoft : .white))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.rowRadius)
                .strokeBorder(isSelected ? Theme.accent.opacity(0.4) : Theme.line))
        .contentShape(Rectangle())
    }

    private func chip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.caption)
        .foregroundStyle(Theme.muted)
    }

    private func dateText(late: Bool) -> String {
        let s = model.service.effectiveSchedule(task)
        if late {
            let n = model.service.daysLate(task)
            return n == 1 ? "1 day late" : "\(n) days late"
        }
        guard let anchor = s.anchor else { return s.kind == .someday ? "Someday" : "" }
        let date = anchor.startDate(in: model.calendar)
        switch s.kind {
        case .date:
            let today = model.today
            let diff = model.calendar.dateComponents(
                [.day], from: today.startDate(in: model.calendar), to: date).day ?? 0
            if diff == 0 { return "Today" }
            if (1..<7).contains(diff) { return date.formatted(.dateTime.weekday(.abbreviated)) }
            return date.formatted(.dateTime.day().month(.abbreviated))
        case .week: return "This week"
        case .month: return date.formatted(.dateTime.month(.wide))
        case .someday: return "Someday"
        case .none: return ""
        }
    }
}
