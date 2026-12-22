import SwiftUI
import TrackerCore

/// One habit period: darker means closer to target; hatched means paused.
struct HeatCell: View {
    let result: PeriodResult
    let color: Color
    var size: CGFloat = 22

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
            .frame(width: size, height: size)
            .help(result.paused ? "Paused" : "\(result.count) / \(result.target)")
    }
}
