import SwiftUI
import TrackerCore

/// A task row of a card. The id is kept as a value, so a deleted task is never read for it.
private struct CardRow: Identifiable {
    let id: UUID
    let task: TaskItem
}

private struct CardSnapshot: Identifiable {
    let view: TimeView
    /// All open tasks plus the held ones, so a completed row keeps its place.
    let all: [CardRow]
    let shown: [CardRow]
    let open: Int
    let done: Int
    /// Open tasks that are not shown.
    let more: Int
    var id: TimeView { view }
}

private struct LateSnapshot: Identifiable {
    let id: UUID
    let name: String
    let colorHex: String
    let fraction: Double
    let late: Int
}

/// The Now tab: open tasks by period, late tasks by project and habit history.
struct OverviewNowView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: TaskSelection
    let onOpen: (SidebarSelection) -> Void
    @State private var cards: [CardSnapshot] = []
    @State private var late: [LateSnapshot] = []
    @State private var habits: [HabitInfo] = []

    private static let rowLimit = 4
    private static let cellSpacing: CGFloat = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12, alignment: .top)],
                      alignment: .leading, spacing: 12) {
                ForEach(cards) { taskCard($0) }
            }
            if !late.isEmpty { lateCard }
            if !habits.isEmpty { habitsCard }
        }
        .task(id: model.revision) { load() }
    }

    // MARK: Task cards

    private func taskCard(_ c: CardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: SidebarView.symbols[c.view] ?? "circle")
                    .foregroundStyle(Theme.color(for: c.view))
                Text(SidebarView.title(c.view)).foregroundStyle(Theme.text)
            }
            .font(.headline)
            if c.view == .today && model.gamificationEnabled {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        counts(c)
                        goal
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        counts(c)
                        goal
                    }
                }
            } else {
                counts(c)
            }
            ForEach(c.shown) { row in
                Divider().overlay(Theme.line)
                OverviewTaskRow(task: row.task, isSelected: selection.ids.contains(row.id)) {
                    selection.click(row.id)
                }
            }
            if c.more > 0 {
                Button("+\(c.more) more") { onOpen(.time(c.view)) }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("\(c.more) more. Open \(SidebarView.title(c.view))")
            }
        }
        .overviewCard()
    }

    private func counts(_ c: CardSnapshot) -> some View {
        (Text("\(c.open) open").bold().foregroundStyle(Theme.text)
            + Text(" · \(c.done) done").foregroundStyle(Theme.muted))
            .font(.caption)
            .fixedSize()
            .accessibilityLabel("\(c.open) open, \(c.done) done")
    }

    private var goal: some View {
        GoalDots(count: model.progress.todayCount, goal: model.progress.todayGoal)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Today's goal")
            .accessibilityValue("\(model.progress.todayCount) of \(model.progress.todayGoal)")
    }

    // MARK: Late, by project

    private var lateCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            cardHeader("Late, by project", detail: "\(late.reduce(0) { $0 + $1.late }) total")
            ForEach(late) { p in
                Divider().overlay(Theme.line)
                Button { onOpen(.project(p.id)) } label: {
                    HStack(spacing: 8) {
                        ProgressPie(fraction: p.fraction, color: Color(hex: p.colorHex))
                            .frame(width: 14, height: 14)
                            .accessibilityHidden(true)
                        Text(p.name)
                            .foregroundStyle(p.late > 0 ? Theme.text : Theme.muted)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text("\(p.late)")
                            .fontWeight(.bold)
                            .foregroundStyle(p.late > 0 ? Theme.late : Theme.success)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("\(p.name), \(p.late) late")
                .accessibilityAction { onOpen(.project(p.id)) }
            }
            if model.gamificationEnabled {
                Text("Complete a late task: +\(XPRules.lateOrRescued) XP rescue bonus.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .overviewCard()
    }

    // MARK: Habits

    private var habitsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardHeader("Habits · last 12 periods", detail: "% of periods hit")
            ForEach(habits) { h in
                Divider().overlay(Theme.line)
                Button { onOpen(.habit(h.id)) } label: {
                    habitRow(h).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(habitLabel(h))
                .accessibilityAction { onOpen(.habit(h.id)) }
            }
        }
        .overviewCard()
    }

    /// One line when it fits; else the cells go below the name, smaller in the narrowest column.
    private func habitRow(_ h: HabitInfo) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                habitName(h).frame(width: 140, alignment: .leading)
                cells(h, size: 22)
                Spacer(minLength: 0)
                habitStats(h)
            }
            stackedHabitRow(h, cellSize: 22)
            stackedHabitRow(h, cellSize: 18)
        }
    }

    private func stackedHabitRow(_ h: HabitInfo, cellSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                habitName(h)
                Spacer(minLength: 0)
                habitStats(h)
            }
            cells(h, size: cellSize)
        }
    }

    private func habitName(_ h: HabitInfo) -> some View {
        HStack(spacing: 7) {
            Image(systemName: h.icon)
                .foregroundStyle(Color(hex: h.colorHex))
                .frame(width: 20)
            VStack(alignment: .leading) {
                Text(h.name)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text("\(h.target)× / \(periodName(h.period))")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    /// A fixed width for 12 cells, newest at the right, so young habits line up with old ones.
    private func cells(_ h: HabitInfo, size: CGFloat) -> some View {
        HStack(spacing: Self.cellSpacing) {
            ForEach(Array(h.cells.enumerated()), id: \.offset) { _, cell in
                HeatCell(result: cell, color: Color(hex: h.colorHex), size: size)
            }
        }
        .frame(width: 12 * size + 11 * Self.cellSpacing, alignment: .trailing)
    }

    private func habitStats(_ h: HabitInfo) -> some View {
        VStack(alignment: .trailing) {
            Text("\(percent(h))%")
                .font(.callout.weight(.bold))
                .foregroundStyle(Theme.text)
            Text("best \(h.best) \(h.suffix)")
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .fixedSize()
    }

    private func percent(_ h: HabitInfo) -> Int { Int((h.percentHit * 100).rounded()) }

    private func periodName(_ p: HabitPeriod) -> String {
        switch p {
        case .day: "day"
        case .week: "week"
        case .month: "month"
        }
    }

    private func habitLabel(_ h: HabitInfo) -> String {
        let recent = h.cells.map { $0.paused ? "paused" : "\($0.count) of \($0.target)" }
            .joined(separator: ", ")
        return "\(h.name), \(h.target) per \(periodName(h.period)). \(percent(h)) percent of periods hit. "
            + "Best run \(h.best). Recent periods, oldest first: \(recent)."
    }

    private func cardHeader(_ title: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline).foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            Text(detail).font(.caption).foregroundStyle(Theme.muted)
        }
    }

    // MARK: Data

    private func load() {
        do {
            let now = try model.stats.overviewNow()
            let held = model.recentlyCompleted
            var leaving = false
            let newCards = now.cards.map { card in
                let previous = cards.first { $0.view == card.view }
                let tasks = keepingRecentlyCompleted(
                    old: previous?.all.map(\.task).filter { !$0.isGone } ?? [], new: card.open, held: held)
                let wasShown = Set(previous?.shown.map(\.id) ?? [])
                let all = tasks.map { CardRow(id: $0.id, task: $0) }
                // A held row that was on the card stays, even as a fifth row.
                let shown = all.enumerated()
                    .filter { $0.offset < Self.rowLimit || (held.contains($0.element.id) && wasShown.contains($0.element.id)) }
                    .map(\.element)
                if completedRowsLeave(old: previous?.shown.map(\.task) ?? [], new: shown.map(\.task)) {
                    leaving = true
                }
                return CardSnapshot(
                    view: card.view, all: all, shown: shown,
                    open: card.open.count, done: card.doneCount,
                    more: card.open.count - shown.filter { !$0.task.isCompleted }.count)
            }
            let newLate = now.lateByProject.map { entry in
                let progress = model.service.progress(for: entry.project)
                return LateSnapshot(
                    id: entry.project.id, name: entry.project.name, colorHex: entry.project.colorHex,
                    fraction: progress.total == 0 ? 0 : Double(progress.done) / Double(progress.total),
                    late: entry.late)
            }
            let newHabits = try model.habits.habits().compactMap {
                HabitInfo.make($0, model: model, detail: true)
            }
            withAnimation(leaving ? .easeInOut(duration: 0.35) : nil) {
                cards = newCards
                late = newLate
                habits = newHabits
            }
        } catch {
            model.lastError = String(describing: error)
        }
    }
}

/// A compact task row: checkbox, title, project. A click selects the task.
private struct OverviewTaskRow: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    let isSelected: Bool
    let onSelect: () -> Void
    @State private var pendingOpenChildren: Int?

    var body: some View {
        if task.isGone {
            EmptyView()
        } else {
            content
        }
    }

    @ViewBuilder private var content: some View {
        let _ = model.revision
        HStack(spacing: 8) {
            CheckOffBox(done: task.isCompleted, size: 14, xp: task.earnedXP) {
                model.toggleCompletion(of: task) { pendingOpenChildren = $0 }
            }
            // The project goes below the title when both do not fit on one line.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    title
                    Spacer(minLength: 0)
                    project
                }
                VStack(alignment: .leading, spacing: 2) {
                    title
                    project
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? Theme.accentSoft : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .completeAllConfirmation(for: task, pending: $pendingOpenChildren)
    }

    private var title: some View {
        Text(task.title)
            .font(.callout)
            .checkOffTitle(done: task.isCompleted)
            .lineLimit(1)
    }

    @ViewBuilder private var project: some View {
        if let p = task.project {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(hex: p.colorHex))
                    .frame(width: 7, height: 7)
                Text(p.name).lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Project \(p.name)")
        }
    }
}

extension View {
    /// Soft white card (spec 15).
    func overviewCard() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(.white))
            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
    }
}
