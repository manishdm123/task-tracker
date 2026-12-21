import SwiftUI

struct ProgressPie: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().stroke(Theme.line, lineWidth: max(2, s / 7))
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(color, style: StrokeStyle(lineWidth: s / 2))
                    .rotationEffect(.degrees(-90))
                    .padding(s / 4)
            }
        }
    }
}
