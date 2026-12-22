import SwiftUI
import TrackerCore

/// Top of the sidebar (spec 8.1): level, XP bar, streak and today's goal dots.
struct PlayerCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let p = model.progress
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Level \(p.level)").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text("\(p.xp) / \(p.next) XP").font(.caption).foregroundStyle(Theme.muted)
            }
            xpBar(fraction(p))
            if p.streak > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill").foregroundStyle(Theme.late)
                    Text("\(p.streak)-day streak").font(.callout).foregroundStyle(Theme.text)
                    if p.freezeUsedYesterday {
                        Image(systemName: "snowflake").foregroundStyle(Color(hex: "#3b8cff"))
                        Text("Freeze used").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            HStack(spacing: 5) {
                GoalDots(count: p.todayCount, goal: p.todayGoal)
                Spacer()
                Text("Today's goal").font(.caption).foregroundStyle(Theme.muted)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(.white))
        .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    private func fraction(_ p: ProgressSnapshot) -> Double {
        let span = p.next - p.floor
        guard span > 0 else { return 1 }
        return min(1, max(0, Double(p.xp - p.floor) / Double(span)))
    }

    /// The XP bar animates to its new width after each check-off (spec 13, step 5).
    private func xpBar(_ value: Double) -> some View {
        Capsule()
            .fill(Theme.line)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.accent, Color(hex: "#c86bff")],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(geo.size.width * value, value > 0 ? 6 : 0))
                }
            }
            .frame(height: 6)
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.6).delay(0.15),
                       value: value)
            .accessibilityElement()
            .accessibilityLabel("Level progress")
            .accessibilityValue("\(Int((value * 100).rounded())) percent")
    }
}

/// Today's goal as dots, plus the count past the goal. Used by the player card and Overview.
struct GoalDots: View {
    let count: Int
    let goal: Int

    var body: some View {
        let filled = min(count, goal)
        HStack(spacing: 5) {
            ForEach(0..<max(goal, 0), id: \.self) { i in
                Circle()
                    .fill(i < filled ? Theme.success : Theme.line)
                    .frame(width: 10, height: 10)
            }
            if count > goal {
                Text("+\(count - goal)").font(.caption).foregroundStyle(Theme.success)
            }
        }
    }
}
