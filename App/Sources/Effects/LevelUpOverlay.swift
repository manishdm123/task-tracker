import SwiftUI
import TrackerCore

/// "Level 5!" over the main area for ~2 s when `model.levelUp` is set; then clears it.
/// `AppModel` stores the level in `lastCelebratedLevel` before it sets `levelUp`, so each level shows once.
struct LevelUpOverlay: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Int?

    var body: some View {
        ZStack {
            if let level = shown {
                Text("Level \(level)!")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 30)
                    .padding(.vertical, 14)
                    .background(
                        Capsule().fill(LinearGradient(colors: [Theme.accent, Color(hex: "#c86bff")],
                                                      startPoint: .leading, endPoint: .trailing)))
                    .shadow(color: Theme.accent.opacity(0.35), radius: 18, y: 6)
                    .transition(reduceMotion
                                ? .opacity
                                : .scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .task(id: model.levelUp) {
            guard let level = model.levelUp, model.gamificationEnabled else {
                withAnimation(.easeOut(duration: 0.3)) { shown = nil }
                return
            }
            withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(duration: 0.45, bounce: 0.4)) {
                shown = level
            }
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                // Cancelled by a newer level or Gamification switched off; that run takes over.
                return
            }
            withAnimation(.easeOut(duration: 0.35)) { shown = nil }
            if model.levelUp == level { model.levelUp = nil }
        }
    }
}

/// "Badge earned: <title>" banners, one at a time for ~3 s each, from `model.newBadges`.
struct BadgeToasts: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: BadgeInfo?

    var body: some View {
        VStack {
            if let info = shown {
                HStack(spacing: 10) {
                    Image(systemName: info.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                    Text("Badge earned: \(info.title)")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Capsule().fill(.white))
                .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.25)))
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .id(info.id)
            }
            Spacer()
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .task(id: model.newBadges.first) { await showNext() }
    }

    private func showNext() async {
        guard model.gamificationEnabled, let id = model.newBadges.first else {
            withAnimation(.easeOut(duration: 0.25)) { shown = nil }
            return
        }
        // Hidden badges are never announced.
        guard let info = BadgeInfo.catalogue.first(where: { $0.id == id }) else {
            model.newBadges.removeFirst()
            return
        }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(duration: 0.4, bounce: 0.3)) {
            shown = info
        }
        do {
            try await Task.sleep(for: .seconds(3))
        } catch {
            // Cancelled: the queue changed (cleared, or this view went away).
            return
        }
        withAnimation(.easeOut(duration: 0.3)) { shown = nil }
        if model.newBadges.first == id { model.newBadges.removeFirst() }
    }
}
