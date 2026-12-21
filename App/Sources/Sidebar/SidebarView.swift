import SwiftUI
import TrackerCore

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SidebarSelection?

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
        _ = model.revision
        let projects = loadProjects()
        return List(selection: $selection) {
            Section {
                ForEach(TimeView.allCases, id: \.self) { view in
                    HStack(spacing: 8) {
                        Image(systemName: Self.symbols[view] ?? "circle")
                            .foregroundStyle(Theme.color(for: view))
                            .frame(width: 20)
                        Text(Self.title(view)).foregroundStyle(Theme.text)
                        Spacer()
                        if let n = count(view), n > 0 {
                            Text("\(n)").font(.callout).foregroundStyle(Theme.muted)
                        }
                    }
                    .tag(SidebarSelection.time(view))
                }
            }
            Section("Projects") {
                ForEach(projects, id: \.id) { p in
                    ProjectSidebarRow(project: p)
                        .tag(SidebarSelection.project(p.id))
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Theme.sidebar)
    }

    private func count(_ view: TimeView) -> Int? {
        do { return try model.service.openTasks(in: view).count } catch {
            model.lastError = String(describing: error)
            return nil
        }
    }

    private func loadProjects() -> [Project] {
        do { return try model.service.projects() } catch {
            model.lastError = String(describing: error)
            return []
        }
    }
}

private struct ProjectSidebarRow: View {
    @Environment(AppModel.self) private var model
    let project: Project

    var body: some View {
        let late = model.service.lateCount(for: project)
        let progress = model.service.progress(for: project)
        let fraction = progress.total == 0 ? 0 : Double(progress.done) / Double(progress.total)
        HStack(spacing: 8) {
            Image(systemName: project.icon)
                .foregroundStyle(Color(hex: project.colorHex))
                .frame(width: 20)
            Text(project.name).foregroundStyle(Theme.text)
            Spacer()
            if late > 0 {
                Text("\(late) late").font(.caption).foregroundStyle(Theme.late)
            }
            ProgressPie(fraction: fraction, color: Color(hex: project.colorHex))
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
