import SwiftUI
import TrackerCore

/// Last week at a glance (spec 12.6), until it is closed. Draws nothing otherwise.
struct WeeklySummaryCard: View {
    @Environment(AppModel.self) private var model

    private struct Line: Identifiable {
        let symbol: String
        let text: String
        var id: String { symbol }
    }

    var body: some View {
        if let week = model.weeklySummary {
            let lines = lines(week)
            // With Gamification off, a week of only habit check-ins has nothing to say.
            if !lines.isEmpty { card(lines) }
        }
    }

    private func card(_ lines: [Line]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Last week").font(.headline).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Button { model.dismissWeeklySummary() } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Close")
                .accessibilityLabel("Close last week's summary")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 12, alignment: .leading)],
                      alignment: .leading, spacing: 8) {
                ForEach(lines) { line in
                    HStack(spacing: 6) {
                        Image(systemName: line.symbol)
                            .foregroundStyle(Theme.accent)
                            .accessibilityHidden(true)
                        Text(line.text).foregroundStyle(Theme.text)
                    }
                    .font(.callout)
                }
            }
        }
        .overviewCard()
    }

    /// A line with the value 0 is left out.
    private func lines(_ week: PeriodStats) -> [Line] {
        let gamified = model.gamificationEnabled
        let streak = model.progress.streak
        var out: [Line] = []
        func add(_ value: Int, _ symbol: String, _ text: String) {
            if value > 0 { out.append(Line(symbol: symbol, text: text)) }
        }
        add(week.done, "checkmark.circle.fill", "\(counted(week.done, "task")) done")
        if gamified {
            add(week.xp, "star.fill", "\(week.xp) XP")
            add(week.ringsFilled, "circle.circle.fill", "\(counted(week.ringsFilled, "ring")) filled")
            add(streak, "flame.fill", "\(streak)-day streak")
        }
        add(week.rescued, "lifepreserver.fill", "\(counted(week.rescued, "late task")) rescued")
        return out
    }
}

/// "1 task", "2 tasks".
func counted(_ n: Int, _ noun: String) -> String {
    "\(n) \(noun)\(n == 1 ? "" : "s")"
}
