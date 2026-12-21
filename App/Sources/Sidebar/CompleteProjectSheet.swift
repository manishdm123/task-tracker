import SwiftUI
import TrackerCore

/// A project the owner asked to complete, with its open task count read when asked (not in a body).
struct CompletingProject: Identifiable {
    let id: UUID
    let name: String
    let openCount: Int
}

extension AppModel {
    /// Open, non-archived tasks of the project (all levels). Nil when the project is General or missing.
    func completingProject(id: UUID) -> CompletingProject? {
        do {
            guard let p = try service.projects().first(where: { $0.id == id }), !p.isDefault else { return nil }
            let open = (p.tasks ?? []).filter { !$0.isGone && !$0.isCompleted && !$0.archived }.count
            return CompletingProject(id: p.id, name: p.name, openCount: open)
        } catch {
            lastError = String(describing: error)
            return nil
        }
    }
}

extension View {
    /// Shows the confirm dialog (no open tasks) or the choice sheet (open tasks) for `item`.
    func completeProjectFlow(item: Binding<CompletingProject?>) -> some View {
        modifier(CompleteProjectFlow(item: item))
    }
}

private struct CompleteProjectFlow: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var item: CompletingProject?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Complete \(item?.name ?? "project")?\(model.gamificationEnabled ? " +50 XP" : "")",
                isPresented: Binding(
                    get: { item?.openCount == 0 },
                    set: { if !$0 { item = nil } }),
                presenting: item
            ) { info in
                Button("Complete project") { complete(info, .complete) }
            }
            .sheet(item: Binding(
                get: { (item?.openCount ?? 0) > 0 ? item : nil },
                set: { if $0 == nil { item = nil } })
            ) { info in
                CompleteProjectSheet(info: info) { choice in complete(info, choice) }
            }
    }

    private func complete(_ info: CompletingProject, _ choice: CompleteProjectChoice) {
        model.perform {
            guard let p = try model.service.projects().first(where: { $0.id == info.id }) else { return }
            switch choice {
            case .complete:
                try model.service.completeProject(p, openTasks: .complete)
            case .move(let targetID):
                guard let target = try model.service.projects().first(where: { $0.id == targetID }) else { return }
                try model.service.completeProject(p, openTasks: .move(to: target))
            }
        }
        item = nil
    }
}

enum CompleteProjectChoice {
    case complete
    case move(UUID)
}

struct CompleteProjectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let info: CompletingProject
    let onChoose: (CompleteProjectChoice) -> Void
    @State private var targets: [(id: UUID, name: String)] = []
    @State private var targetID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Complete \(info.name)").font(.title2.bold())
            Text("\(info.openCount) open \(info.openCount == 1 ? "task" : "tasks")")
                .foregroundStyle(Theme.muted)
            Button {
                onChoose(.complete)
            } label: {
                choiceLabel("Complete them too")
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Move them to").foregroundStyle(Theme.text)
                    Picker("Project", selection: $targetID) {
                        ForEach(targets, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .labelsHidden()
                }
                Button {
                    if let targetID { onChoose(.move(targetID)) }
                } label: {
                    choiceLabel("Move them and complete")
                }
                .buttonStyle(.plain)
                .disabled(targetID == nil)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 380)
        .task { loadTargets() }
    }

    private func choiceLabel(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accentSoft))
            .contentShape(Rectangle())
    }

    private func loadTargets() {
        do {
            let all = try model.service.projects().filter { $0.id != info.id }
            targets = all.map { ($0.id, $0.name) }
            targetID = all.first(where: \.isDefault)?.id ?? all.first?.id
        } catch {
            model.lastError = String(describing: error)
        }
    }
}
