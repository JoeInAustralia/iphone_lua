import SwiftUI

/// The scripts in the Documents folder: open one, make a new one, or
/// delete one. Shortcuts' Run Lua Script action offers the same scripts.
struct ScriptsView: View {
    /// The open script.
    let current: String
    let onOpen: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scripts: [String] = []
    @State private var isNaming = false
    @State private var newName = ""
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                ForEach(scripts, id: \.self) { name in
                    Button {
                        onOpen(name)
                        dismiss()
                    } label: {
                        HStack {
                            Label(name, systemImage: "doc.text")
                                .foregroundStyle(.primary)
                            Spacer()
                            if name == current {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                    .accessibilityIdentifier("script-\(name)")
                    .deleteDisabled(name == current)
                }
                .onDelete { offsets in
                    for name in offsets.map({ scripts[$0] }) {
                        do {
                            try ScriptLibrary.delete(name)
                        } catch {
                            problem = error.localizedDescription
                        }
                    }
                    reload()
                }
            }
            .navigationTitle("Scripts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        newName = ""
                        isNaming = true
                    } label: {
                        Label("New Script", systemImage: "plus")
                    }
                    .accessibilityIdentifier("newScriptButton")
                }
            }
            .alert("New Script", isPresented: $isNaming) {
                TextField("Name", text: $newName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("newScriptName")
                Button("Cancel", role: .cancel) {}
                Button("Create") { create() }
            } message: {
                Text("Shortcuts can run it with the Run Lua Script action.")
            }
            .alert("Could Not Do That", isPresented: Binding {
                problem != nil
            } set: { if !$0 { problem = nil } }) {
                Button("OK") {}
            } message: {
                Text(problem ?? "")
            }
            .onAppear(perform: reload)
        }
    }

    static let template = """
    -- When a shortcut runs this script, shortcuts.input() is the action's
    -- input, and what the script returns is the action's result.
    local input = shortcuts.input()


    """

    private func reload() {
        scripts = ScriptLibrary.scripts()
    }

    private func create() {
        do {
            let name = try ScriptLibrary.newName(newName)
            try ScriptLibrary.create(name, text: Self.template)
            onOpen(name)
            dismiss()
        } catch {
            problem = error.localizedDescription
        }
    }
}
