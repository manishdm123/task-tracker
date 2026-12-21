import SwiftUI
import TrackerCore

enum SidebarSelection: Hashable {
    case time(TimeView)
    case project(UUID)
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: SidebarSelection? = .time(.today)
    @State private var selectedTask: UUID?

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView(selection: $selection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } content: {
            Group {
                switch selection {
                case .time(let view):
                    TimeListView(view: view, selectedTask: $selectedTask)
                case .project(let id):
                    ProjectPlaceholder(id: id)
                case nil:
                    Text("Select a list").foregroundStyle(Theme.muted)
                }
            }
            .navigationSplitViewColumnWidth(min: 340, ideal: 480)
            .background(Theme.bg)
        } detail: {
            Text("Select a task")
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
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

/// Stand-in until the project page is built.
private struct ProjectPlaceholder: View {
    @Environment(AppModel.self) private var model
    let id: UUID
    @State private var name = "Project"

    var body: some View {
        Text(name)
            .font(.system(size: 28, weight: .bold))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(28)
            .task(id: LoadKey(id: id, revision: model.revision)) {
                do {
                    name = try model.service.projects().first { $0.id == id }?.name ?? "Project"
                } catch {
                    model.lastError = String(describing: error)
                }
            }
    }

    private struct LoadKey: Hashable { let id: UUID; let revision: Int }
}
