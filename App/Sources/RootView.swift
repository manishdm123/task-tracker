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
    @State private var selection: SidebarSelection? = .time(.today)
    @State private var selectedTask: UUID?

    private var openProjectID: UUID? {
        if case .project(let id) = selection { id } else { nil }
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView(selection: $selection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } content: {
            Group {
                switch selection {
                case .overview:
                    OverviewView(selectedTask: $selectedTask, onOpen: { selection = $0 })
                case .time(let view):
                    TimeListView(view: view, selectedTask: $selectedTask)
                case .project(let id):
                    ProjectView(id: id, selectedTask: $selectedTask)
                case .habit(let id):
                    HabitView(id: id).id(id)
                case nil:
                    Text("Select a list").foregroundStyle(Theme.muted)
                }
            }
            .navigationSplitViewColumnWidth(min: 340, ideal: selection == .overview ? 680 : 480)
            .background(Theme.bg)
            .overlay {
                if model.gamificationEnabled {
                    LevelUpOverlay()
                    BadgeToasts()
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if selection != nil {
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
                if let selectedTask {
                    // `self.` is required: the if-let above shadows selectedTask with a constant.
                    TaskDetailView(id: selectedTask, onSelectTask: { self.selectedTask = $0 })
                        .id(selectedTask)
                } else {
                    Text("Select a task")
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Theme.bg)
        }
        .onChange(of: selection) { selectedTask = nil }
        .task(id: model.revision) { model.refreshProjectChoices() }
        .sheet(isPresented: Binding(get: { model.showBadges && model.gamificationEnabled },
                                    set: { model.showBadges = $0 })) {
            BadgesView()
        }
        .sheet(isPresented: $model.showNewTask) {
            NewTaskPanel(presetProject: openProjectID, presetParent: selectedTask)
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
