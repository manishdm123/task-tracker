import SwiftUI
import TrackerCore

/// Popover content: quick choices on the left, a month calendar on the right.
struct WhenPicker: View {
    @Environment(AppModel.self) private var model
    let current: Schedule
    var hasParent = false
    let onPick: (Schedule) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(model.quickScheduleChoices(hasParent: hasParent), id: \.label) { label, schedule in
                    Button { onPick(schedule) } label: {
                        Text(label)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(current == schedule ? Theme.accent : Theme.text)
                            .frame(width: 100, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8)
                                .fill(current == schedule ? Theme.accentSoft : .clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            DatePicker("", selection: pickBinding, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.calendar, model.calendar)
                .environment(\.timeZone, model.calendar.timeZone)
                .frame(width: 240)
        }
        .padding(14)
    }

    /// Displays the current date (or today); only a user selection calls `onPick`.
    private var pickBinding: Binding<Date> {
        Binding(
            get: {
                if current.kind == .date, let a = current.anchor { return a.startDate(in: model.calendar) }
                return model.today.startDate(in: model.calendar)
            },
            set: { onPick(.date(Day($0, calendar: model.calendar))) })
    }
}
