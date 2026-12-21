import SwiftUI
import TrackerCore

/// Value snapshot of one habit, built outside `body`.
struct HabitInfo: Identifiable, Equatable {
    let id: UUID
    let name: String
    let icon: String
    let colorHex: String
    let period: HabitPeriod
    let count: Int
    let target: Int
    let paused: Bool
    /// The target from the next period on; differs from `target` while an edit is pending.
    let nextTarget: Int
    var cells: [PeriodResult] = []
    var percentHit = 0.0
    var best = 0

    var fraction: Double { target == 0 ? 0 : min(Double(count) / Double(target), 1) }
    var suffix: String {
        switch period { case .day: "d"; case .week: "wk"; case .month: "mo" }
    }
    var periodWord: String {
        switch period { case .day: "today"; case .week: "this week"; case .month: "this month" }
    }

    /// Returns nil when the habit was deleted or detached.
    @MainActor
    static func make(_ h: Habit, model: AppModel, detail: Bool) -> HabitInfo? {
        if h.isDeleted || h.modelContext == nil { return nil }
        let cur = model.habits.currentResult(h)
        var info = HabitInfo(id: h.id, name: h.name, icon: h.icon, colorHex: h.colorHex,
                             period: h.period, count: cur.count, target: cur.target,
                             paused: model.habits.isPaused(h, on: model.today),
                             nextTarget: model.habits.nextTarget(h))
        if detail {
            // One full history, reused for the grid, % hit and best run.
            let all = model.habits.results(h, lastPeriods: Int.max)
            info.cells = Array(all.suffix(12))
            info.percentHit = TrackerCore.percentHit(info.cells)
            info.best = bestRun(all)
        }
        return info
    }
}

struct HabitView: View {
    @Environment(AppModel.self) private var model
    let id: UUID
    @State private var info: HabitInfo?
    @State private var loaded = false
    @State private var editing = false

    var body: some View {
        Group {
            if let info {
                content(info)
            } else if loaded {
                Text("This habit is no longer available.").foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Color.clear
            }
        }
        .task(id: model.revision) { load() }
        .sheet(isPresented: $editing) {
            if let info {
                HabitSheet(habitID: info.id, name: info.name, icon: info.icon,
                           colorHex: info.colorHex, target: info.nextTarget, period: info.period)
            }
        }
    }

    @ViewBuilder
    private func content(_ info: HabitInfo) -> some View {
        let color = Color(hex: info.colorHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 8) {
                    Image(systemName: info.icon).foregroundStyle(color)
                    Text(info.name).font(.title.bold()).foregroundStyle(Theme.text)
                    Spacer()
                    Button("Edit…") { editing = true }
                }
                HStack(spacing: 20) {
                    HabitRing(fraction: info.fraction, color: color, paused: info.paused,
                              size: 96, lineWidth: 10, habitID: info.id)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(info.count) / \(info.target) \(info.periodWord)")
                            .font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                        if info.paused {
                            Text("Paused").font(.callout).foregroundStyle(Theme.muted)
                        }
                        HStack {
                            Button("Check in") { checkIn() }
                                .buttonStyle(.borderedProminent).tint(color)
                            Button("Remove one") { removeOne() }
                                .disabled(info.count == 0)
                        }
                        .disabled(info.paused)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Last 12 periods").font(.caption).foregroundStyle(Theme.muted)
                    HStack(spacing: 4) {
                        ForEach(Array(info.cells.enumerated()), id: \.offset) { _, cell in
                            HeatCell(result: cell, color: color)
                        }
                    }
                }
                HStack(spacing: 32) {
                    stat("\(Int((info.percentHit * 100).rounded()))%", "of periods hit")
                    stat("\(info.best)", "best run")
                }
                Button(info.paused ? "Resume" : "Pause") { togglePause(info) }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading) {
            Text(value).font(.title2.bold()).foregroundStyle(Theme.text)
            Text(label).font(.caption).foregroundStyle(Theme.muted)
        }
    }

    private func habit() throws -> Habit? {
        try model.habits.habits(includeArchived: true).first { $0.id == id }
    }

    private func load() {
        do {
            if let h = try habit() { info = HabitInfo.make(h, model: model, detail: true) } else { info = nil }
            loaded = true
        } catch {
            model.lastError = String(describing: error)
        }
    }

    private func checkIn() {
        do {
            if let h = try habit() { model.checkIn(h) }
        } catch {
            model.lastError = String(describing: error)
        }
    }

    private func removeOne() {
        model.perform { if let h = try habit() { try model.habits.removeCheckIn(h) } }
    }

    private func togglePause(_ info: HabitInfo) {
        model.perform {
            guard let h = try habit() else { return }
            if info.paused { try model.habits.resume(h) } else { try model.habits.pause(h) }
        }
    }
}

private struct HeatCell: View {
    let result: PeriodResult
    let color: Color

    var body: some View {
        let shade = result.target == 0 ? 0 : min(Double(result.count) / Double(result.target), 1)
        RoundedRectangle(cornerRadius: 4)
            .fill(result.paused ? Theme.line.opacity(0.5) : color.opacity(shade == 0 ? 0.08 : 0.2 + 0.8 * shade))
            .overlay {
                if result.paused {
                    Canvas { ctx, size in
                        var path = Path()
                        var x = -size.height
                        while x < size.width {
                            path.move(to: CGPoint(x: x, y: size.height))
                            path.addLine(to: CGPoint(x: x + size.height, y: 0))
                            x += 5
                        }
                        ctx.stroke(path, with: .color(Theme.muted.opacity(0.7)), lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            .frame(width: 22, height: 22)
            .help(result.paused ? "Paused" : "\(result.count) / \(result.target)")
    }
}
