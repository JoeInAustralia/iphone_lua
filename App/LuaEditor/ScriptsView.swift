import SwiftUI

/// The app's first screen: the scripts in the Documents folder. Tap one to
/// open it; make, rename, duplicate and delete them here. Shortcuts' Run Lua
/// Script action offers the same scripts.
struct ScriptsView: View {
    let scripts: [String]
    let onOpen: (String) -> Void
    /// Called after the scripts in the folder change.
    let onChange: () -> Void

    @State private var isNaming = false
    @State private var isRenaming = false
    @State private var isDeleting = false
    /// The script being renamed or deleted.
    @State private var subject = ""
    @State private var typedName = ""
    @State private var problem: String?

    var body: some View {
        List {
            ForEach(scripts, id: \.self, content: row)
        }
        .overlay {
            if scripts.isEmpty {
                ContentUnavailableView("No Scripts", systemImage: "doc.text",
                                       description: Text("Tap + to make one."))
            }
        }
        .navigationTitle("Scripts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    typedName = ""
                    isNaming = true
                } label: {
                    Label("New Script", systemImage: "plus")
                }
                .accessibilityIdentifier("newScriptButton")
            }
        }
        .alert("New Script", isPresented: $isNaming) {
            nameField
            Button("Cancel", role: .cancel) {}
            Button("Create", action: create)
        } message: {
            Text("Shortcuts can run it with the Run Lua Script action.")
        }
        .alert("Rename Script", isPresented: $isRenaming) {
            nameField
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                perform { try ScriptLibrary.rename(subject, to: typedName) }
            }
        } message: {
            Text("Shortcuts and scripts that use \(subject) need the new name.")
        }
        .alert("Delete \(subject)?", isPresented: $isDeleting) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                perform { try ScriptLibrary.delete(subject) }
            }
        } message: {
            Text("You can't undo this.")
        }
        .alert("Could Not Do That", isPresented: Binding {
            problem != nil
        } set: { if !$0 { problem = nil } }) {
            Button("OK") {}
        } message: {
            Text(problem ?? "")
        }
    }

    private var nameField: some View {
        TextField("Name", text: $typedName)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    private func row(_ name: String) -> some View {
        HStack {
            Button {
                onOpen(name)
            } label: {
                Label {
                    Text(name).foregroundStyle(Color.primary)
                } icon: {
                    Image(systemName: "doc.text")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("script-\(name)")
            Menu {
                actions(for: name)
            } label: {
                Label("Actions for \(name)", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .padding(.vertical, 6)
                    .padding(.leading, 12)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("actions-\(name)")
        }
        // Without this, a tap anywhere in the row would press both buttons.
        .buttonStyle(.borderless)
        .contextMenu { actions(for: name) }
        .swipeActions(allowsFullSwipe: false) {
            // Not a destructive button: that would take the row away before
            // the question is answered.
            Button("Delete") { askToDelete(name) }
                .tint(.red)
            Button("Rename") { askToRename(name) }
                .tint(.orange)
        }
    }

    @ViewBuilder
    private func actions(for name: String) -> some View {
        Button {
            askToRename(name)
        } label: {
            Label("Rename", systemImage: "pencil")
        }
        Button {
            perform { try ScriptLibrary.duplicate(name) }
        } label: {
            Label("Duplicate", systemImage: "plus.square.on.square")
        }
        Button(role: .destructive) {
            askToDelete(name)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    static let template = """
    -- When a shortcut runs this script, shortcuts.input() is the action's
    -- input, and what the script returns is the action's result.
    local input = shortcuts.input()


    """

    private func askToRename(_ name: String) {
        subject = name
        typedName = ScriptLibrary.displayName(name)
        isRenaming = true
    }

    private func askToDelete(_ name: String) {
        subject = name
        isDeleting = true
    }

    private func create() {
        perform {
            let name = try ScriptLibrary.newName(typedName)
            try ScriptLibrary.create(name, text: Self.template)
            onOpen(name)
        }
    }

    /// Changes the folder, then updates the list and shows any problem.
    private func perform<Result>(_ change: () throws -> Result) {
        do {
            _ = try change()
        } catch {
            problem = error.localizedDescription
        }
        onChange()
    }
}
