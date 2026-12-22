import SwiftUI
import TrackerCore

/// The one checkbox used by every task and subtask (spec 13).
///
/// On a completion the user started here, it plays the check-off sequence:
/// the box fills with the accent colour and pops to ~1.25 (~180 ms), six dots
/// burst outward (~600 ms), and "+N XP" floats up and fades (~1.1 s).
/// The burst and the float need Gamification on and Reduce Motion off;
/// with Reduce Motion the box only fades.
struct CheckOffBox: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let done: Bool
    var size: CGFloat = 18
    /// XP stored on the task once it is complete (`TaskItem.earnedXP`).
    var xp: Int = 0
    let action: () -> Void

    /// The `revision` when this box was clicked to complete. The completion that write
    /// causes (directly, or after the "Complete all" prompt) plays the effect here only;
    /// other boxes showing the same task stay quiet.
    @State private var armedAt: Int?
    /// Each increment plays the pop.
    @State private var pops = 0
    /// Each increment plays the burst and the float.
    @State private var bursts = 0
    /// XP shown by the float that is playing.
    @State private var shownXP = 0

    var body: some View {
        Button {
            armedAt = done ? nil : model.revision
            action()
        } label: {
            box
                // A plain button only takes clicks on drawn pixels; the clear centre
                // would pass clicks to the row. Make the whole box (plus margin) hit.
                .padding(4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-4)
        .accessibilityLabel(done ? "Mark as not done" : "Mark as done")
        .onChange(of: done) { _, isDone in
            // Snapshot-based rows (detail, subtasks) see `done` change one load after the write,
            // so allow one revision. A prompt that was cancelled earlier is stale by then.
            // A bulk Complete floats one total instead.
            if isDone, let armedAt, model.revision - armedAt <= 1, armedAt > model.lastBulkRevision { play() }
            armedAt = nil
        }
    }

    private var box: some View {
        let radius = Theme.checkboxRadius
        return RoundedRectangle(cornerRadius: radius)
            .strokeBorder(done ? Theme.accent : Theme.muted, lineWidth: 1.5)
            .background(RoundedRectangle(cornerRadius: radius).fill(done ? Theme.accent : .clear))
            .overlay {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.55, weight: .bold))
                    .foregroundStyle(.white)
                    .opacity(done ? 1 : 0)
            }
            .frame(width: size, height: size)
            .animation(.easeOut(duration: reduceMotion ? 0.25 : 0.12), value: done)
            .keyframeAnimator(initialValue: 1.0, trigger: pops) { content, scale in
                content.scaleEffect(scale)
            } keyframes: { _ in
                CubicKeyframe(1.25, duration: 0.08)
                SpringKeyframe(1.0, duration: 0.1, spring: .snappy)
            }
            .background { Burst(trigger: bursts, size: size) }
            .overlay { XPFloat(xp: shownXP, trigger: bursts, rise: 24, leadingInset: size + 6) }
    }

    private func play() {
        guard !reduceMotion else { return }
        pops += 1
        guard model.gamificationEnabled else { return }
        shownXP = xp
        bursts += 1
    }
}

/// Six small dots in the view colours that fly outward and fade (~600 ms).
private struct Burst: View {
    let trigger: Int
    let size: CGFloat

    /// Directions and colours follow the v3 mockup.
    private static let sparks: [(dx: CGFloat, dy: CGFloat, color: Color)] = [
        (-26, -22, Theme.accent), (24, -26, Theme.late), (30, 8, Theme.success),
        (-30, 10, Color(hex: "#ef5da8")), (0, -34, Color(hex: "#3b8cff")), (-14, 26, Color(hex: "#f2b01e")),
    ]

    var body: some View {
        // Scale the mockup offsets (made for a 20 pt box) to this box.
        let k = max(size, 16) / 20
        let sparks = Self.sparks
        Color.clear
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { content, t in
                content.overlay {
                    ZStack {
                        ForEach(sparks.indices, id: \.self) { i in
                            let s = sparks[i]
                            Circle()
                                .fill(s.color)
                                .frame(width: 5, height: 5)
                                .scaleEffect(1 - 0.4 * t)
                                .offset(x: s.dx * k * t, y: s.dy * k * t)
                        }
                    }
                    // Hidden at rest (0) and once finished (1).
                    .opacity(t > 0 && t < 1 ? 1 - t * t : 0)
                }
            } keyframes: { _ in
                // Jump to the start without a velocity spike (a 1 ms keyframe overshoots).
                MoveKeyframe(0.0)
                CubicKeyframe(1.0, duration: 0.6, startVelocity: 3, endVelocity: 0)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// "+N XP" that rises and fades (~1.1 s). Shared by checkboxes and habit rings.
struct XPFloat: View {
    let xp: Int
    let trigger: Int
    /// How far it rises, in points.
    var rise: CGFloat = 24
    /// When set, the text starts this far right of the host's leading edge (beside a checkbox,
    /// over the title, as in the mockup). When nil, it is centred on the host (habit rings).
    var leadingInset: CGFloat?
    /// Where the text starts above the host's centre, in points. Nil: 6 beside a box, 12 centred.
    var lift: CGFloat?
    /// With Reduce Motion: the text fades in place.
    var fadeOnly = false

    var body: some View {
        Color.clear
            .keyframeAnimator(initialValue: FloatFrame(), trigger: trigger) { content, f in
                content.overlay(alignment: leadingInset == nil ? .center : .leading) {
                    if xp > 0 {
                        Text("+\(xp) XP")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(Theme.accent)
                            .fixedSize()
                            .scaleEffect(fadeOnly ? 1 : f.scale, anchor: leadingInset == nil ? .center : .leading)
                            .offset(x: leadingInset ?? 0, y: fadeOnly ? 0 : f.y)
                            .opacity(f.opacity)
                    }
                }
            } keyframes: { _ in
                // Each track jumps to its start with a MoveKeyframe. A 1 ms reset keyframe
                // hands the next keyframe a huge velocity (the text flipped and flew off).
                KeyframeTrack(\.y) {
                    MoveKeyframe(4)
                    CubicKeyframe(-rise * 0.35, duration: 0.22)
                    CubicKeyframe(-rise - 8, duration: 0.88)
                }
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(0)
                    LinearKeyframe(1, duration: 0.22)
                    LinearKeyframe(1, duration: 0.3)
                    CubicKeyframe(0, duration: 0.58)
                }
                KeyframeTrack(\.scale) {
                    MoveKeyframe(0.8)
                    SpringKeyframe(1.1, duration: 0.22, startVelocity: 0)
                    CubicKeyframe(1.0, duration: 0.88)
                }
            }
            .offset(y: -(lift ?? (leadingInset == nil ? 12 : 6)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    struct FloatFrame {
        var y: CGFloat = 0
        var opacity: Double = 0
        var scale: CGFloat = 1
    }
}

extension View {
    /// Title style for a task: muted with a strikethrough once done; the colour fades.
    func checkOffTitle(done: Bool) -> some View {
        self.strikethrough(done)
            .foregroundStyle(done ? Theme.muted : Theme.text)
            .animation(.easeInOut(duration: 0.3), value: done)
    }
}
