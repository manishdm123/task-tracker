import SwiftUI
import TrackerCore

private struct ProjectInfo: Identifiable {
    let id: UUID
    let name: String
    let icon: String
    let colorHex: String
    let late: Int
    let fraction: Double
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SidebarSelection?
    @State private var counts: [TimeView: Int] = [:]
    @State private var projects: [ProjectInfo] = []

    private static let symbols: [TimeView: String] = [
        .today: "sun.max.fill", .thisWeek: "calendar", .thisMonth: "calendar.badge.clock",
        .upcoming: "calendar.badge.plus", .someday: "archivebox",
    ]

    private static func title(_ v: TimeView) -> String {
        switch v {
        case .today: "Today"
        case .thisWeek: "This Week"
        case .thisMonth: "This Month"
        case .upcoming: "Upcoming"
        case .someday: "Someday"
        }
    }

    var body: some View {
        List(selection: $selection) {
            Section {
                ForEach(TimeView.allCases, id: \.self) { view in
                    HStack(spacing: 8) {
                        Image(systemName: Self.symbols[view] ?? "circle")
                            .foregroundStyle(Theme.color(for: view))
                            .frame(width: 20)
                        Text(Self.title(view)).foregroundStyle(Theme.text)
                        Spacer()
                        if let n = counts[view], n > 0 {
                            Text("\(n)").font(.callout).foregroundStyle(Theme.muted)
                        }
                    }
                    .tag(SidebarSelection.time(view))
                }
            }
            Section("Projects") {
                ForEach(projects) { p in
                    ProjectSidebarRow(info: p)
                        .tag(SidebarSelection.project(p.id))
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Theme.sidebar)
        .task(id: model.revision) { load() }
    }

    private func load() {
        do {
            var newCounts: [TimeView: Int] = [:]
            for view in TimeView.allCases {
                newCounts[view] = try model.service.openTasks(in: view).count
            }
            let loaded = try model.service.projects().map { p -> ProjectInfo in
                let progress = model.service.progress(for: p)
                return ProjectInfo(
                    id: p.id, name: p.name, icon: p.icon, colorHex: p.colorHex,
                    late: model.service.lateCount(for: p),
                    fraction: progress.total == 0 ? 0 : Double(progress.done) / Double(progress.total))
            }
            counts = newCounts
            projects = loaded
        } catch {
            model.lastError = String(describing: error)
        }
    }
}

private struct ProjectSidebarRow: View {
    let info: ProjectInfo

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: info.icon)
                .foregroundStyle(Color(hex: info.colorHex))
                .frame(width: 20)
            Text(info.name).foregroundStyle(Theme.text)
            Spacer()
            if info.late > 0 {
                Text("\(info.late) late").font(.caption).foregroundStyle(Theme.late)
            }
            ProgressPie(fraction: info.fraction, color: Color(hex: info.colorHex))
                .frame(width: 14, height: 14)
        }
    }
}

private struct ProgressPie: View {
    let fraction: Double
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: 2)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: 7))
                .rotationEffect(.degrees(-90))
                .padding(3.5)
        }
    }
}
