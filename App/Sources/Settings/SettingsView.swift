import SwiftUI

/// Minimal Settings window (Phase 2). Full Settings arrives in Phase 4.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("gamificationEnabled") private var gamificationEnabled = true
    @AppStorage("checkOffSound") private var checkOffSound = true

    var body: some View {
        Form {
            Section {
                Toggle("Gamification", isOn: $gamificationEnabled)
                Text("Hides XP, levels, streaks and badges. Your progress keeps counting.")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            if gamificationEnabled {
                Section {
                    Stepper(value: goalBinding, in: 1...10) {
                        Text("Daily goal: \(model.progress.todayGoal) per day")
                    }
                    Text("Applies from today")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
            }
            Section {
                Toggle("Check-off sound", isOn: $checkOffSound)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var goalBinding: Binding<Int> {
        Binding(
            get: { model.progress.todayGoal },
            set: { goal in model.perform { try model.game.setDailyGoal(goal) } })
    }
}
