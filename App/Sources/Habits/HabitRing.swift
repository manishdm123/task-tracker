import SwiftUI
import TrackerCore

/// Progress ring for one habit period. Reusable: the sidebar and the habit page both use it.
/// `onTap` is the check-in action; the ring is not tappable while paused.
struct HabitRing: View {
    let fraction: Double
    let color: Color
    var paused = false
    var size: CGFloat = 20
    var lineWidth: CGFloat = 3
    var onTap: (() -> Void)?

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
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())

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
