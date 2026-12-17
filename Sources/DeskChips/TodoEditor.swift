import AppKit
import SwiftUI

/// The fields being edited. An ObservableObject because @State needs macros the
/// Command Line Tools don't ship.
final class TodoDraft: ObservableObject {
    @Published var title: String
    @Published var notes: String
    @Published var status: Todo.Status
    @Published var hasDue: Bool
    @Published var due: Date
    let original: Todo?

    init(_ t: Todo?) {
        original = t
        title = t?.title ?? ""
        notes = t?.notes ?? ""
        status = t?.status ?? .open
        hasDue = t?.due != nil
        due = t?.due ?? Calendar.current.startOfDay(for: Date())
    }

    var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    func result() -> Todo {
        var t = original ?? Todo(title: "")
        t.title = cleanTitle
        t.notes = notes
        t.status = status
        t.due = hasDue ? Calendar.current.startOfDay(for: due) : nil
        return t
    }
}

struct TodoEditorView: View {
    @ObservedObject var draft: TodoDraft
    let save: () -> Void
    let cancel: () -> Void
    let delete: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("What do you want to get done?", text: $draft.title)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 14, weight: .semibold))
            VStack(alignment: .leading, spacing: 5) {
                Text("Notes").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                TextEditor(text: $draft.notes)
                    .font(.system(size: 13))
                    .frame(height: 130)
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
            }
            HStack(spacing: 10) {
                Text("Status").font(.system(size: 12, weight: .semibold)).frame(width: 52, alignment: .leading)
                Picker("Status", selection: $draft.status) {
                    ForEach(Todo.Status.allCases, id: \.self) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 230)
            }
            HStack(spacing: 10) {
                Text("Due").font(.system(size: 12, weight: .semibold)).frame(width: 52, alignment: .leading)
                Toggle("Has a due day", isOn: $draft.hasDue).labelsHidden()
                DatePicker("Due day", selection: $draft.due, displayedComponents: .date)
                    .labelsHidden()
                    .disabled(!draft.hasDue)
                    .opacity(draft.hasDue ? 1 : 0.4)
            }
            HStack {
                if let delete {
                    Button("Delete…", role: .destructive, action: delete)
                }
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(draft.original == nil ? "Add to-do" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.cleanTitle.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 400)
    }
}

/// A normal window that can take typing (the chip panels never can).
final class EditorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Opens one editor window at a time for adding or changing a to-do.
final class TodoEditor: NSObject, NSWindowDelegate {
    private let store: TodoStore
    private var window: EditorPanel?

    init(store: TodoStore) { self.store = store }

    func open(_ id: UUID?) {
        window?.close()
        let draft = TodoDraft(id.flatMap(store.todo))
        let isNew = draft.original == nil
        let w = EditorPanel(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = isNew ? "New to-do" : "Edit to-do"
        w.isReleasedWhenClosed = false
        w.level = .floating
        w.delegate = self
        let view = TodoEditorView(
            draft: draft,
            save: { [weak self, weak w] in
                guard let self, !draft.cleanTitle.isEmpty else { return }
                if isNew { self.store.add(draft.result()) } else { self.store.update(draft.result()) }
                w?.close()
            },
            cancel: { [weak w] in w?.close() },
            delete: isNew ? nil : { [weak self, weak w] in
                guard let self, let w, let t = draft.original else { return }
                let alert = NSAlert()
                alert.messageText = "Delete “\(t.title)”?"
                alert.informativeText = "It's removed for good. To keep it for your records, close it instead."
                alert.addButton(withTitle: "Delete")
                alert.addButton(withTitle: "Cancel")
                alert.buttons[0].hasDestructiveAction = true
                alert.beginSheetModal(for: w) { answer in
                    if answer == .alertFirstButtonReturn { self.store.delete(t.id); w.close() }
                }
            })
        w.contentView = NSHostingView(rootView: view)
        w.setContentSize(w.contentView!.fittingSize)
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ note: Notification) {
        if (note.object as? EditorPanel) === window { window = nil }
    }
}
