import SwiftUI
import TrackerCore

enum SidebarSelection: Hashable {
    case overview
    case time(TimeView)
    case project(UUID)
    case habit(UUID)
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var page: SidebarSelection? = .time(.today)
    @State private var selection = TaskSelection()

    private var openProjectID: UUID? {
        if case .project(let id) = page { id } else { nil }
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView(selection: $page)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } content: {
            // Not a Group: its modifiers would restart on each page, and lose the column width.
            ZStack {
                switch page {
                case .overview:
                    OverviewView(selection: $selection, onOpen: { page = $0 })
                case .time(let view):
                    TimeListView(view: view, selection: $selection)
                case .project(let id):
                    ProjectView(id: id, selection: $selection)
                case .habit(let id):
                    HabitView(id: id).id(id)
                case nil:
                    Text("Select a list").foregroundStyle(Theme.muted)
                }
            }
            .navigationSplitViewColumnWidth(min: 340, ideal: 480)
            .background(OverviewColumnWidth(isOverview: page == .overview))
            .background(Theme.bg)
            .overlay {
                if model.gamificationEnabled {
                    LevelUpOverlay()
                    BadgeToasts()
                }
            }
            .overlay(alignment: .bottom) {
                if model.gamificationEnabled { BulkXPFloat() }
            }
            .overlay(alignment: .bottomTrailing) {
                if page != nil, !selection.isMultiple {
                    Button { model.showNewTask = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(Theme.accent))
                            .shadow(color: Theme.accent.opacity(0.35), radius: 8, y: 3)
                    }
                    .buttonStyle(.plain)
                    .help("New task (⌘N)")
                    .padding(20)
                }
            }
        } detail: {
            Group {
                if let task = selection.single {
                    TaskDetailView(id: task, onSelectTask: { selection.click($0) })
                        .id(task)
                } else {
                    Text(selection.isMultiple ? "\(selection.ids.count) tasks selected" : "Select a task")
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Theme.bg)
        }
        .onChange(of: page) { selection.clear() }
        .task(id: model.revision) { model.refreshProjectChoices() }
        .sheet(isPresented: Binding(get: { model.showBadges && model.gamificationEnabled },
                                    set: { model.showBadges = $0 })) {
            BadgesView()
        }
        .sheet(isPresented: $model.showNewTask) {
            NewTaskPanel(presetProject: openProjectID, presetParent: selection.single)
        }
        .alert("Something went wrong",
               isPresented: Binding(get: { model.lastError != nil },
                                    set: { if !$0 { model.lastError = nil } })) {
            Button("OK", role: .cancel) { model.lastError = nil }
        } message: {
            Text(model.lastError ?? "")
        }
    }
}
