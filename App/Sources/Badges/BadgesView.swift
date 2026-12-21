import SwiftUI
import TrackerCore

/// The Badges sheet (from the sidebar trophy button): every visible badge,
/// earned ones in colour with the date, locked ones grey with the hint.
struct BadgesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var earned: [BadgeID: Date] = [:]

    /// One colour per badge, from the view palette, so the grid does not read as one block.
    private static let palette = ["#7c5cff", "#f2b01e", "#ef5da8", "#3b8cff", "#2fbf71", "#f2994a"]

    var body: some View {
        let catalogue = BadgeInfo.catalogue
        let count = catalogue.filter { earned[$0.id] != nil }.count
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Badges").font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.text)
                Text("\(count) of \(catalogue.count) earned").font(.callout).foregroundStyle(Theme.muted)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(Array(catalogue.enumerated()), id: \.element.id) { index, info in
                        BadgeCell(info: info, earnedAt: earned[info.id],
                                  color: Color(hex: Self.palette[index % Self.palette.count]))
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .padding(24)
        .frame(width: 560, height: 520)
        .background(Theme.bg)
        .task(id: model.revision) { load() }
    }

    private func load() {
        do {
            earned = Dictionary(try model.game.earnedBadges().map { ($0.0, $0.1) },
                                uniquingKeysWith: { min($0, $1) })
        } catch {
            model.lastError = String(describing: error)
        }
    }
}

private struct BadgeCell: View {
    @Environment(AppModel.self) private var model
    let info: BadgeInfo
    let earnedAt: Date?
    let color: Color

    var body: some View {
        let isEarned = earnedAt != nil
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(isEarned ? color.opacity(0.14) : Theme.line.opacity(0.6))
                    .frame(width: 58, height: 58)
                Image(systemName: info.symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(isEarned ? color : Theme.muted.opacity(0.55))
                if !isEarned {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .padding(4)
                        .background(Circle().fill(.white))
                        .offset(x: 21, y: 21)
                }
            }
            Text(info.title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(isEarned ? Theme.text : Theme.muted)
            Group {
                if let earnedAt {
                    Text("Earned \(model.format(earnedAt) { $0.day().month(.abbreviated).year() })")
                        .foregroundStyle(color)
                } else {
                    Text(info.hint).foregroundStyle(Theme.muted)
                }
            }
            .font(.caption)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .top)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .strokeBorder(isEarned ? color.opacity(0.35) : Theme.line))
        .accessibilityElement(children: .combine)
    }
}
