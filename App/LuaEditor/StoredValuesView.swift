import LuaHomeWidget
import LuaRuntime
import SwiftUI

/// What scripts keep with the `storage` library: the shared values, and those
/// of each script. Shown in a sheet.
struct StorageView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var places = SharedFolder.storage.places(of: ScriptLibrary.scripts())

    var body: some View {
        NavigationStack {
            List {
                Section {
                    link("Shared by All Scripts", SharedFolder.storage.shared)
                    if FileManager.default.fileExists(atPath: SharedFolder.storage.code.path) {
                        link("Run Lua Code in Shortcuts", SharedFolder.storage.code)
                    }
                }
                if !places.present.isEmpty {
                    Section("Scripts") {
                        ForEach(places.present) { link($0.script, $0.url) }
                    }
                }
                if !places.gone.isEmpty {
                    Section {
                        ForEach(places.gone) { link($0.script, $0.url) }
                            .onDelete { offsets in
                                for index in offsets { SharedFolder.storage.forget(places.gone[index]) }
                                update()
                            }
                    } header: {
                        Text("Scripts That Are Gone")
                    } footer: {
                        Text("These were deleted or replaced outside the app. Swipe left to delete what they stored.")
                    }
                }
            }
            .navigationTitle("Stored Values")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear(perform: update)
        }
    }

    private func link(_ title: String, _ url: URL) -> some View {
        NavigationLink(title) { StoredValuesView(title: title, url: url) }
    }

    private func update() {
        places = SharedFolder.storage.places(of: ScriptLibrary.scripts())
    }
}

/// The values in one file of the `storage` library.
struct StoredValuesView: View {
    let title: String
    private let values: LuaStoredValues
    @State private var items: [LuaStoredValues.Item] = []
    @State private var problem: String?
    @State private var isClearing = false

    init(title: String, url: URL) {
        self.title = title
        values = LuaStoredValues(url: url)
    }

    var body: some View {
        List {
            if let problem {
                Text(problem).foregroundStyle(.red)
            }
            ForEach(items) { item in
                NavigationLink {
                    StoredValueView(item: item)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                        if let module = item.module {
                            Text("Module \(module)").font(.caption).foregroundStyle(.secondary)
                        }
                        // A long value would take a while to lay out.
                        Text(item.text.prefix(200))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .onDelete { offsets in
                let keys = offsets.map { items[$0].key }
                change { for key in keys { try values.remove(key) } }
            }
        }
        .overlay {
            if items.isEmpty, problem == nil {
                ContentUnavailableView("Nothing Stored", systemImage: "tray",
                                       description: Text("Scripts keep values here with storage.set."))
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button("Delete All", role: .destructive) { isClearing = true }
                    .disabled(items.isEmpty)
            }
        }
        .alert("Delete all stored values?", isPresented: $isClearing) {
            Button("Cancel", role: .cancel) {}
            Button("Delete All", role: .destructive) { change { try values.removeAll() } }
        } message: {
            Text("\(title): you can't undo this.")
        }
        .onAppear { change {} }
    }

    /// Makes a change, and shows what is there then.
    private func change(_ body: () throws -> Void) {
        problem = nil
        do {
            try body()
            items = try values.items()
        } catch {
            items = (try? values.items()) ?? []
            problem = (error as? LuaError)?.message ?? error.localizedDescription
        }
    }
}

/// All of one value.
private struct StoredValueView: View {
    let item: LuaStoredValues.Item

    var body: some View {
        ScrollView {
            Text(item.text)
                .font(.body.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The stored values of one script, in a sheet of their own.
struct ScriptValuesSheet: View {
    let script: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            StoredValuesView(title: script, url: SharedFolder.storage.url(for: script, in: ScriptLibrary.directory))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}
