import SwiftUI
import TrackerCore

/// The Overview page (spec 14): what is open now, and the history.
struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @Binding var selectedTask: UUID?
    /// Opens another sidebar page: a list, a project or a habit.
    let onOpen: (SidebarSelection) -> Void
    @State private var tab = Tab.now

    private enum Tab: String, CaseIterable {
        case now = "Now"
        case history = "History"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // The switch moves below the title in a narrow column.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        title
                        Spacer()
                        tabPicker
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        title
                        tabPicker
                    }
                }
                WeeklySummaryCard()
                switch tab {
                case .now: OverviewNowView(selectedTask: $selectedTask, onOpen: onOpen)
                case .history: OverviewHistoryView()
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentMargins(.bottom, 86, for: .scrollContent)
        .background(Theme.bg)
    }

    private var title: some View {
        // `today` is not observable; the revision bumps when the day changes.
        let _ = model.revision
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.accent)
                Text("Overview")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Theme.text)
            }
            Text(model.format(model.today.startDate(in: model.calendar)) {
                $0.weekday(.wide).day().month(.wide)
            })
            .font(.callout)
            .foregroundStyle(Theme.muted)
        }
    }

    private var tabPicker: some View {
        Picker("Overview tab", selection: $tab) {
            ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}
