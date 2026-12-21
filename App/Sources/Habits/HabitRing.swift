import SwiftUI
import TrackerCore

/// Progress ring for one habit period. Reusable: the sidebar and the habit page both use it.
/// `onTap` is the check-in action; the ring is not tappable while paused.
/// With a `habitID`, the ring floats "+N XP" after each check-in of that habit
/// (Gamification on, Reduce Motion off), wherever the check-in came from.
struct HabitRing: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let fraction: Double
    let color: Color
    var paused = false
    var size: CGFloat = 20
    var lineWidth: CGFloat = 3
    var habitID: UUID?
    var onTap: (() -> Void)?
    @State private var floats = 0
    @State private var floatXP = 0

    var body: some View {
        let ring = ZStack {
            Circle().stroke(Theme.line, lineWidth: lineWidth)
            if paused {
                Circle()
                    .stroke(Theme.muted.opacity(0.6),
                            style: StrokeStyle(lineWidth: lineWidth, dash: [2, 2]))
            } else {
                Circle()
                    .trim(from: 0, to: min(max(fraction, 0), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(duration: 0.5, bounce: 0.25),
                               value: fraction)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if size >= 40 {
                XPFloat(xp: floatXP, trigger: floats, rise: 24)
            } else {
                // Small ring (sidebar List row): float beside the ring with a short rise,
                // so the text stays inside the row instead of being clipped by it.
                XPFloat(xp: floatXP, trigger: floats, rise: 2, leadingInset: size + 6, lift: 0)
            }
        }
        .contentShape(Circle())
        .onChange(of: model.lastCheckIn) { _, gain in
            guard let gain, gain.habitID == habitID, model.gamificationEnabled, !reduceMotion else { return }
            floatXP = gain.xp
            floats += 1
        }

        if let onTap, !paused {
            Button(action: onTap) { ring }
                .buttonStyle(.plain)
                .help("Check in")
                .accessibilityLabel("Check in")
        } else {
            ring
        }
    }
}
