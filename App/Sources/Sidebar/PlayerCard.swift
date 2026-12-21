import SwiftUI
import TrackerCore

/// Top of the sidebar (spec 8.1): level, XP bar, streak and today's goal dots.
struct PlayerCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let p = model.progress
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Level \(p.level)").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text("\(p.xp) / \(p.next) XP").font(.caption).foregroundStyle(Theme.muted)
            }
            ProgressView(value: fraction(p))
                .tint(Theme.accent)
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
            goalDots(p)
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

    private func goalDots(_ p: ProgressSnapshot) -> some View {
        let filled = min(p.todayCount, p.todayGoal)
        return HStack(spacing: 5) {
            ForEach(0..<max(p.todayGoal, 0), id: \.self) { i in
                Circle()
                    .fill(i < filled ? Theme.success : Theme.line)
                    .frame(width: 10, height: 10)
            }
            if p.todayCount > p.todayGoal {
                Text("+\(p.todayCount - p.todayGoal)").font(.caption).foregroundStyle(Theme.success)
            }
            Spacer()
            Text("Today's goal").font(.caption).foregroundStyle(Theme.muted)
        }
    }
}
