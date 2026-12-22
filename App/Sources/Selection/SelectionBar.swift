import AppKit
import SwiftUI
import TrackerCore

/// Applies a click on a row: ⌘ adds or removes it, ⇧ extends to it, else it alone is selected.
@MainActor
func handleTap(_ id: UUID, order: [UUID], selection: inout TaskSelection) {
    // The keys as they were at the click, not as they are now.
    let flags = NSApp.currentEvent.flatMap { $0.type == .leftMouseUp || $0.type == .leftMouseDown ? $0.modifierFlags : nil }
        ?? NSEvent.modifierFlags
    selection.tap(id, in: order, command: flags.contains(.command), shift: flags.contains(.shift))
}

extension AppModel {
    /// The multi-selection when the row `id` is part of one, else nil.
    func selectedTasks(with id: UUID, selection: TaskSelection, order: @escaping () -> [UUID]) -> SelectedTasks? {
        guard selection.isMultiple, selection.ids.contains(id) else { return nil }
        return selectedTasks(selection, order: order)
    }

    fileprivate func selectedTasks(_ selection: TaskSelection, order: @escaping () -> [UUID]) -> SelectedTasks {
        SelectedTasks(count: selection.ids.count) { [self] in
            tasks(order().filter(selection.ids.contains))
        }
    }
}

extension View {
    /// Adds multi-select to a list's scroll view: ⌘A, Esc and the selection bar.
    /// `order` gives the open tasks on screen, in drawn order. Rows call `focus.take()` on a tap.
    func multiSelect(_ selection: Binding<TaskSelection>, order: @escaping () -> [UUID],
                     focus: ListFocus,
                     onDeleted: @escaping (Set<UUID>) -> Void) -> some View {
        modifier(MultiSelect(selection: selection, order: order, focus: focus, onDeleted: onDeleted))
    }
}

private struct MultiSelect: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var selection: TaskSelection
    let order: () -> [UUID]
    let focus: ListFocus
    let onDeleted: (Set<UUID>) -> Void

    func body(content: Content) -> some View {
        content
            // Row taps and controls win; this gets clicks on the list background.
            .onTapGesture { focus.take() }
            // The keyboard focus goes to a clear view beside the scroll view, not around it.
            // A text editor inside the list then keeps its own ⌘A and Esc.
            .background {
                ListKeyTarget(focus: focus, canSelectAll: { !order().isEmpty },
                              onSelectAll: { selection.selectAll(order()) },
                              onEscape: {
                                  guard selection.isMultiple else { return false }
                                  selection.clear()
                                  return true
                              })
            }
            .overlay(alignment: .bottom) {
                if selection.isMultiple {
                    SelectionBar(selected: model.selectedTasks(selection, order: order), onDeleted: onDeleted)
                }
            }
    }
}

/// The dark bar with the bulk actions (spec 9.9). It shows icons only when the labels do not fit.
struct SelectionBar: View {
    @Environment(AppModel.self) private var model
    let selected: SelectedTasks
    /// Called before a delete with the ids of the tasks and all their descendants.
    let onDeleted: (Set<UUID>) -> Void
    @State private var dating = TaskRequest()
    @State private var completion = TaskRequest()
    @State private var deletion = TaskRequest()

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(labels: true)
            bar(labels: false)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 18)
        .modifier(CompleteAllConfirmation(count: completion.openSubtasks,
                                          isPresented: $completion.isPresented) {
            model.completeAll(model.tasks(completion.ids), includeOpenChildren: true)
        })
        .modifier(DeleteConfirmation(request: $deletion, onDeleted: onDeleted))
    }

    private func bar(labels: Bool) -> some View {
        HStack(spacing: labels ? 4 : 1) {
            Text("\(selected.count) selected")
                .fontWeight(.bold)
                .monospacedDigit()
                .fixedSize()
                .padding(.leading, 6)
                .padding(.trailing, labels ? 8 : 3)
            action("Today", "sun.max.fill", Theme.color(for: .today), labels) {
                reschedule(selected.tasks(), to: .date(model.today))
            }
            action("This week", "calendar", Theme.color(for: .thisWeek), labels) {
                reschedule(selected.tasks(), to: .week(containing: model.today, calendar: model.calendar))
            }
            action("Date…", "calendar.badge.clock", Theme.color(for: .thisMonth), labels) {
                dating.open(for: selected.tasks())
            }
            .popover(isPresented: $dating.isPresented, arrowEdge: .top) {
                WhenPicker(current: .none) { schedule in
                    dating.isPresented = false
                    reschedule(model.tasks(dating.ids), to: schedule)
                }
            }
            Menu {
                ProjectChoiceButtons { id in
                    model.perform(withProject: id) { try model.service.bulkMove(selected.tasks(), to: $0) }
                }
            } label: {
                SelectionBarLabel(title: "Move", symbol: "folder", color: .white, showsTitle: labels)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Move to project")
            .accessibilityLabel("Move to project")
            action("Someday", "archivebox", Theme.color(for: .someday), labels) {
                reschedule(selected.tasks(), to: .someday)
            }
            action("Complete", "checkmark", .white, labels, perform: complete)
            action("Delete", "trash", .white, labels) { deletion.open(for: selected.tasks()) }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule().fill(Theme.text))
        .shadow(color: .black.opacity(0.25), radius: 15, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Actions for the selected tasks")
    }

    private func action(_ title: String, _ symbol: String, _ color: Color, _ showsTitle: Bool,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            SelectionBarLabel(title: title, symbol: symbol, color: color, showsTitle: showsTitle)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func reschedule(_ tasks: [TaskItem], to schedule: Schedule) {
        model.perform { try model.service.bulkReschedule(tasks, to: schedule) }
    }

    /// Completes the selection, or asks first when open subtasks are not selected.
    private func complete() {
        let tasks = selected.tasks()
        let open = model.service.openDescendantsOutside(tasks)
        if open > 0 {
            completion.open(for: tasks, openSubtasks: open)
        } else {
            model.completeAll(tasks, includeOpenChildren: false)
        }
    }
}

private struct SelectionBarLabel: View {
    let title: String
    let symbol: String
    let color: Color
    let showsTitle: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 16)
            if showsTitle { Text(title).foregroundStyle(.white).fixedSize() }
        }
        .padding(.horizontal, showsTitle ? 8 : 5)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(hovering ? 0.12 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

/// The total "+N XP" of a bulk Complete, above the place of the bar. It stays in the page
/// when the bar hides, so the float can finish.
struct BulkXPFloat: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        XPFloat(xp: model.lastBulkGain?.xp ?? 0, trigger: model.lastBulkGain?.serial ?? 0,
                fadeOnly: reduceMotion)
            .frame(width: 1, height: 1)
            .padding(.bottom, 66)
    }
}
