import SwiftUI
import MarkdownUI
import TrackerCore

struct NoteLogView: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    @State private var entries: [NoteEntry] = []
    @State private var draft = ""
    @FocusState private var draftFocused: Bool

    private var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        if task.isGone {
            EmptyView()
        } else {
            log
        }
    }

    private var log: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draft)
                        .focused($draftFocused)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 70)
                    if draft.isEmpty {
                        Text("Add follow-up… (Markdown)")
                            .foregroundStyle(Theme.muted)
                            .padding(.leading, 5).padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                }
                HStack {
                    Spacer()
                    Button("Add") { add() }
                        .keyboardShortcut(draftFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                        .disabled(trimmed.isEmpty)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.line))

            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                NoteEntryView(entry: entry, isOriginal: index == entries.count - 1)
            }
        }
        .task(id: LoadKey(id: task.id, revision: model.revision)) {
            guard !task.isGone else { entries = []; return }
            entries = model.service.noteLog(for: task)
        }
    }

    private struct LoadKey: Hashable { let id: UUID; let revision: Int }

    private func add() {
        let body = trimmed
        guard !body.isEmpty else { return }
        // Keep the draft when the save failed.
        if model.perform({ _ = try model.service.addNote(to: task, body: body) }) { draft = "" }
    }
}

private struct NoteEntryView: View {
    @Environment(AppModel.self) private var model
    let entry: NoteEntry
    let isOriginal: Bool
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var editorFocused: Bool

    var body: some View {
        let _ = model.revision
        let editable = model.service.isEditable(entry)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(model.format(entry.createdAt) { $0.day().month(.abbreviated).hour().minute() })
                    .font(.caption.weight(.medium)).foregroundStyle(Theme.muted)
                if let edited = entry.editedAt {
                    Text("edited \(model.format(edited) { $0.hour().minute() })")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                if isOriginal { tag("original note", Theme.accent) }
                if case .agent(let name) = Author(raw: entry.authorRaw) { tag("via \(name)", Theme.success) }
                Spacer()
                if editable {
                    Button {
                        draft = entry.body
                        editing = true
                        editorFocused = true
                    } label: { Image(systemName: "pencil") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(Theme.muted)
                        .accessibilityLabel("Edit note")
                } else {
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.muted)
                        .accessibilityLabel("Locked")
                }
            }
            if editing {
                TextEditor(text: $draft)
                    .focused($editorFocused)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 70)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg))
                HStack {
                    Spacer()
                    Button("Cancel") { editing = false }
                    Button("Save") { save() }
                        .keyboardShortcut(editorFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .buttonStyle(.borderless)
            } else {
                Markdown(entry.body).markdownTheme(.basic)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.line))
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    private func save() {
        let body = draft
        // Keep the editor and draft open when the save failed.
        if model.perform({ try model.service.editNote(entry, body: body) }) { editing = false }
    }
}
