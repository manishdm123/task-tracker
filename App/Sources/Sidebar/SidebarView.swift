import SwiftUI
import TrackerCore

struct ProjectInfo: Identifiable {
    let id: UUID
    let isDefault: Bool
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
    @State private var completedProjects: [ProjectInfo] = []
    @State private var completedExpanded = false
    @State private var completing: CompletingProject?
    @State private var showNewProject = false
    @State private var renaming: ProjectInfo?
    @State private var deleting: ProjectInfo?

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
                        .contextMenu {
                            if !p.isDefault {
                                Button("Complete project…") { completing = model.completingProject(id: p.id) }
                                Button("Rename…") { renaming = p }
                                Button("Delete", role: .destructive) { deleting = p }
                            }
                        }
                }
                if !completedProjects.isEmpty {
                    DisclosureGroup(isExpanded: $completedExpanded) {
                        ForEach(completedProjects) { p in
                            ProjectSidebarRow(info: p)
                                .tag(SidebarSelection.project(p.id))
                        }
                    } label: {
                        Text("Completed projects").foregroundStyle(Theme.muted)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Theme.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.gamificationEnabled { PlayerCard() }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button { showNewProject = true } label: {
                    Label("New project", systemImage: "plus")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.muted)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .task(id: model.revision) { load() }
        .completeProjectFlow(item: $completing)
        .sheet(isPresented: $showNewProject) {
            NewProjectSheet { id in selection = .project(id) }
        }
        .sheet(item: $renaming) { RenameProjectSheet(projectID: $0.id, currentName: $0.name) }
        .confirmationDialog(
            "Delete \(deleting?.name ?? "project")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { info in
            Button("Delete", role: .destructive) { delete(info) }
        } message: { _ in
            Text("Open tasks move to General. Projects with completed tasks are archived.")
        }
    }

    private func delete(_ info: ProjectInfo) {
        model.perform {
            guard let p = try model.service.projects().first(where: { $0.id == info.id }) else { return }
            try model.service.deleteProject(p)
            if selection == .project(info.id) { selection = .time(.today) }
        }
    }

    private func load() {
        do {
            var newCounts: [TimeView: Int] = [:]
            for view in TimeView.allCases {
                newCounts[view] = try model.service.openTasks(in: view).count
            }
            func info(_ p: Project) -> ProjectInfo {
                let progress = model.service.progress(for: p)
                return ProjectInfo(
                    id: p.id, isDefault: p.isDefault, name: p.name, icon: p.icon, colorHex: p.colorHex,
                    late: model.service.lateCount(for: p),
                    fraction: progress.total == 0 ? 0 : Double(progress.done) / Double(progress.total))
            }
            let loaded = try model.service.projects().map(info)
            let done = try model.service.completedProjects().map(info)
            counts = newCounts
            projects = loaded
            completedProjects = done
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
