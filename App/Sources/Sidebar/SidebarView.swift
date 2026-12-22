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
    @State private var habits: [HabitInfo] = []
    @State private var showNewHabit = false
    @State private var editingHabit: HabitInfo?
    @State private var archivingHabit: HabitInfo?

    static let symbols: [TimeView: String] = [
        .today: "sun.max.fill", .thisWeek: "calendar", .thisMonth: "calendar.badge.clock",
        .upcoming: "calendar.badge.plus", .someday: "archivebox",
    ]

    static func title(_ v: TimeView) -> String {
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
                HStack(spacing: 8) {
                    Image(systemName: "square.grid.2x2.fill")
                        .foregroundStyle(Theme.accent)
                        .frame(width: 20)
                    Text("Overview").foregroundStyle(Theme.text)
                }
                .tag(SidebarSelection.overview)
                ForEach(TimeView.allCases, id: \.self) { view in
                    if view == .upcoming {
                        timeRow(view)
                    } else {
                        timeRow(view).taskDropTarget(.time(view)) { model.drop($0, on: view) }
                    }
                }
            }
            Section("Projects") {
                // General is outside the reorderable rows, so nothing can go above it.
                ForEach(projects.filter(\.isDefault)) { projectRow($0) }
                ForEach(movableProjects) { p in
                    projectRow(p)
                        .contextMenu {
                            Button("Complete project…") { completing = model.completingProject(id: p.id) }
                            Button("Rename…") { renaming = p }
                            Divider()
                            moveButton("Move up", p, by: -1)
                            moveButton("Move down", p, by: 1)
                            Divider()
                            Button("Delete", role: .destructive) { deleting = p }
                        }
                }
                .onMove { from, to in
                    var ids = movableProjects.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    reorder(ids)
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
            Section("Habits") {
                ForEach(habits) { h in
                    HabitSidebarRow(info: h) { checkIn(h) }
                        .tag(SidebarSelection.habit(h.id))
                        .contextMenu {
                            Button("Remove one check-in") { mutate(h) { try model.habits.removeCheckIn($0) } }
                                .disabled(h.count == 0)
                            Button("Edit…") { editingHabit = h }
                            Button(h.paused ? "Resume" : "Pause") {
                                mutate(h) { h.paused ? try model.habits.resume($0) : try model.habits.pause($0) }
                            }
                            Button("Archive…", role: .destructive) { archivingHabit = h }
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
            HStack(spacing: 12) {
                Menu {
                    Button("New project") { showNewProject = true }
                    Button("New habit") { showNewHabit = true }
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("New project or habit")
                Spacer()
                if model.gamificationEnabled {
                    Button { model.showBadges = true } label: { Image(systemName: "trophy") }
                        .buttonStyle(.plain)
                        .help("Badges")
                        .accessibilityLabel("Badges")
                }
                SettingsLink { Image(systemName: "gearshape") }
                    .buttonStyle(.plain)
                    .help("Settings")
            }
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .task(id: model.revision) { load() }
        .completeProjectFlow(item: $completing)
        .sheet(isPresented: $showNewProject) {
            NewProjectSheet { id in selection = .project(id) }
        }
        .sheet(isPresented: $showNewHabit) {
            HabitSheet { id in selection = .habit(id) }
        }
        .sheet(item: $editingHabit) {
            HabitSheet(habitID: $0.id, name: $0.name, icon: $0.icon, colorHex: $0.colorHex,
                       target: $0.nextTarget, period: $0.period)
        }
        .confirmationDialog(
            "Archive \(archivingHabit?.name ?? "habit")?",
            isPresented: Binding(get: { archivingHabit != nil }, set: { if !$0 { archivingHabit = nil } }),
            presenting: archivingHabit
        ) { info in
            Button("Archive", role: .destructive) { archive(info) }
        } message: { _ in
            Text("The habit leaves the sidebar. Its XP stays.")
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

    private func timeRow(_ view: TimeView) -> some View {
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

    private func projectRow(_ p: ProjectInfo) -> some View {
        ProjectSidebarRow(info: p)
            .taskDropTarget(.project(p.id)) { model.drop($0, onProject: p.id) }
            .tag(SidebarSelection.project(p.id))
    }

    private var movableProjects: [ProjectInfo] { projects.filter { !$0.isDefault } }

    private func moveButton(_ title: String, _ p: ProjectInfo, by step: Int) -> some View {
        let ids = steppedOrder(movableProjects.map(\.id), moving: p.id, by: step)
        return Button(title) { if let ids { reorder(ids) } }
            .disabled(ids == nil)
    }

    private func reorder(_ ids: [UUID]) {
        // Shown at once, so a dragged row does not jump back until the reload.
        projects = projects.filter(\.isDefault) + ids.compactMap { id in projects.first { $0.id == id } }
        model.perform { try model.service.reorderProjects(ids) }
    }

    private func delete(_ info: ProjectInfo) {
        model.perform {
            guard let p = try model.service.projects().first(where: { $0.id == info.id }) else { return }
            try model.service.deleteProject(p)
            if selection == .project(info.id) { selection = .time(.today) }
        }
    }

    private func mutate(_ info: HabitInfo, _ work: (Habit) throws -> Void) {
        model.perform {
            guard let h = try model.habits.habits().first(where: { $0.id == info.id }) else { return }
            try work(h)
        }
    }

    private func checkIn(_ info: HabitInfo) {
        do {
            guard let h = try model.habits.habits().first(where: { $0.id == info.id }) else { return }
            model.checkIn(h)
        } catch {
            model.lastError = String(describing: error)
        }
    }

    private func archive(_ info: HabitInfo) {
        let saved = model.perform {
            guard let h = try model.habits.habits().first(where: { $0.id == info.id }) else { return }
            try model.habits.archive(h)
        }
        if saved, selection == .habit(info.id) { selection = .time(.today) }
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
            // A deleted completed project is archived: it keeps its XP but leaves the sidebar.
            let done = try model.service.completedProjects().filter { !$0.archived }.map(info)
            habits = try model.habits.habits().compactMap { HabitInfo.make($0, model: model, detail: false) }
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

private struct HabitSidebarRow: View {
    let info: HabitInfo
    let onCheckIn: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HabitRing(fraction: info.fraction, color: Color(hex: info.colorHex),
                      paused: info.paused, size: 18, lineWidth: 3, habitID: info.id, onTap: onCheckIn)
            Text(info.name).foregroundStyle(Theme.text)
                .contentShape(Rectangle())
            Spacer()
            Text(info.paused ? "paused" : "\(info.count)/\(info.target) \(info.suffix)")
                .font(.caption).foregroundStyle(Theme.muted)
        }
    }
}
