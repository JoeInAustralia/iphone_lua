import SwiftUI
import UniformTypeIdentifiers

/// The app's first screen: the scripts in the Documents folder and its
/// folders, which can be shared and imported as zip archives. Tap one to open
/// it; make, import, share, rename, move, duplicate and delete them here.
/// Shortcuts' Run Lua Script action offers the same scripts.
struct ScriptsView: View {
    let contents: ScriptContents
    let onOpen: (String) -> Void
    /// Called with the files chosen to import.
    let onImport: ([URL]) -> Void
    /// Called after something in the folder changes.
    let onChange: () -> Void

    /// What the user is typing a name for.
    private enum Naming: Equatable {
        case newScript(folder: String)
        case newFolder(parent: String)
        /// A new folder, to move a script into.
        case newFolderFor(script: String)
        case script(String)
        case folder(String)
    }

    private struct Inspected: Identifiable {
        var script: String
        var id: String { script }
    }

    private struct Notice {
        var title: String
        var message: String
    }

    /// Kept when the alert closes, so that its texts do not change meanwhile.
    @State private var naming = Naming.newScript(folder: "")
    @State private var isNaming = false
    @State private var typedName = ""
    /// The script or folder to delete.
    @State private var condemned = ScriptContents.Row(path: "", isFolder: false, depth: 0)
    @State private var isDeleting = false
    /// Whether stored values would be deleted with it.
    @State private var condemnsValues = false
    @State private var isShowingStorage = false
    /// The script whose stored values show.
    @State private var inspected: Inspected?
    @State private var notice: Notice?
    @State private var isImporting = false
    /// The folder being shared, zipped.
    @State private var shared: SharedArchive?
    /// The folders whose contents show, one on each line.
    @AppStorage(ScriptsView.openFoldersKey) private var openFolderList = ""

    private static let openFoldersKey = "openScriptFolders"

    private var openFolders: Set<String> { Self.folders(in: openFolderList) }

    private static func folders(in list: String) -> Set<String> {
        Set(list.split(separator: "\n").map(String.init))
    }

    /// Shows what is in a folder that was added.
    static func reveal(_ folder: String) {
        let list = UserDefaults.standard.string(forKey: openFoldersKey) ?? ""
        let folders = folders(in: list).union([folder]).sorted()
        UserDefaults.standard.set(folders.joined(separator: "\n"), forKey: openFoldersKey)
    }

    var body: some View {
        List {
            ForEach(contents.rows(open: openFolders)) { row in
                if row.isFolder {
                    folderRow(row)
                } else {
                    scriptRow(row)
                }
            }
        }
        .overlay {
            if contents == ScriptContents() {
                ContentUnavailableView("No Scripts", systemImage: "doc.text",
                                       description: Text("Tap + to make one."))
            }
        }
        .navigationTitle("Scripts")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        ask(.newFolder(parent: ""))
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                    Button {
                        isImporting = true
                    } label: {
                        Label("Import Scripts or Zip", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        isShowingStorage = true
                    } label: {
                        Label("Stored Values", systemImage: "tray.full")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
                .accessibilityIdentifier("scriptsMenu")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    ask(.newScript(folder: ""))
                } label: {
                    Label("New Script", systemImage: "plus")
                }
                .accessibilityIdentifier("newScriptButton")
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.importableTypes,
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): onImport(urls)
            case .failure(let error): notice = Notice(title: "Could Not Do That", message: error.localizedDescription)
            }
        }
        .sheet(item: $shared) { archive in
            ShareSheet(url: archive.url)
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .sheet(isPresented: $isShowingStorage) { StorageView() }
        .sheet(item: $inspected) { ScriptValuesSheet(script: $0.script) }
        .alert(namingTitle, isPresented: $isNaming) {
            TextField("Name", text: $typedName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button(namingAction, action: useName)
        } message: {
            Text(namingMessage)
        }
        .alert("Delete \(condemned.path)?", isPresented: $isDeleting) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                perform {
                    if condemned.isFolder {
                        try ScriptLibrary.deleteFolder(condemned.path)
                    } else {
                        try ScriptLibrary.delete(condemned.path)
                    }
                }
            }
        } message: {
            Text(deletingMessage)
        }
        .alert(notice?.title ?? "", isPresented: Binding {
            notice != nil
        } set: { if !$0 { notice = nil } }) {
            Button("OK") {}
        } message: {
            Text(notice?.message ?? "")
        }
    }

    /// Zip archives and Lua files, whichever app on the device defines what
    /// those are.
    private static let importableTypes: [UTType] = {
        let other = UTType(filenameExtension: "lua")
        return [.luaScript, .zip] + (other.map { $0 == .luaScript ? [] : [$0] } ?? [])
    }()

    // MARK: Rows

    private func scriptRow(_ row: ScriptContents.Row) -> some View {
        rowContent(row) {
            onOpen(row.path)
        } label: {
            Label {
                Text(row.title).foregroundStyle(Color.primary)
            } icon: {
                Image(systemName: "doc.text")
            }
        } actions: {
            scriptActions(row)
        }
    }

    private func folderRow(_ row: ScriptContents.Row) -> some View {
        let isOpen = openFolders.contains(row.path)
        return rowContent(row) {
            withAnimation { setFolder(row.path, open: !isOpen) }
        } label: {
            HStack {
                Label {
                    Text(row.title).foregroundStyle(Color.primary)
                } icon: {
                    Image(systemName: "folder")
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .accessibilityHidden(true)
            }
        } actions: {
            folderActions(row)
        }
    }

    private func rowContent(_ row: ScriptContents.Row, onTap: @escaping () -> Void,
                            @ViewBuilder label: () -> some View,
                            @ViewBuilder actions: () -> some View) -> some View {
        let menu = actions()
        let state = !row.isFolder ? "" : openFolders.contains(row.path) ? "Open" : "Closed"
        return HStack {
            Button(action: onTap) {
                label()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier((row.isFolder ? "folder-" : "script-") + row.path)
            .accessibilityValue(state)
            Menu {
                menu
            } label: {
                Label("Actions for \(row.path)", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .padding(.vertical, 6)
                    .padding(.leading, 12)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("actions-\(row.path)")
        }
        .padding(.leading, CGFloat(row.depth) * 24)
        // Without this, a tap anywhere in the row would press both buttons.
        .buttonStyle(.borderless)
        .contextMenu { menu }
        .swipeActions(allowsFullSwipe: false) {
            // Not a destructive button: that would take the row away before
            // the question is answered.
            Button("Delete") { askToDelete(row) }
                .tint(.red)
            Button("Rename") { askToRename(row) }
                .tint(.orange)
        }
    }

    @ViewBuilder
    private func scriptActions(_ row: ScriptContents.Row) -> some View {
        if let url = ScriptLibrary.url(for: row.path) {
            ShareLink(item: url)
        }
        Button {
            askToRename(row)
        } label: {
            Label("Rename", systemImage: "pencil")
        }
        Menu {
            let folder = (row.path as NSString).deletingLastPathComponent
            if !folder.isEmpty {
                Button("Out of Folders") { move(row.path, to: "") }
            }
            ForEach(contents.folders.filter { $0 != folder }, id: \.self) { folder in
                Button {
                    move(row.path, to: folder)
                } label: {
                    Label(folder, systemImage: "folder")
                }
            }
            Button {
                ask(.newFolderFor(script: row.path))
            } label: {
                Label("New Folder", systemImage: "folder.badge.plus")
            }
        } label: {
            Label("Move To", systemImage: "folder")
        }
        Button {
            perform { try ScriptLibrary.duplicate(row.path) }
        } label: {
            Label("Duplicate", systemImage: "plus.square.on.square")
        }
        Button {
            inspected = Inspected(script: row.path)
        } label: {
            Label("Stored Values", systemImage: "tray.full")
        }
        Button(role: .destructive) {
            askToDelete(row)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    @ViewBuilder
    private func folderActions(_ row: ScriptContents.Row) -> some View {
        Button {
            share(row.path)
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        Button {
            ask(.newScript(folder: row.path))
        } label: {
            Label("New Script Here", systemImage: "doc.badge.plus")
        }
        Button {
            ask(.newFolder(parent: row.path))
        } label: {
            Label("New Folder Here", systemImage: "folder.badge.plus")
        }
        Button {
            askToRename(row)
        } label: {
            Label("Rename", systemImage: "pencil")
        }
        Button(role: .destructive) {
            askToDelete(row)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    // MARK: Questions

    private var namingTitle: String {
        switch naming {
        case .newScript: "New Script"
        case .newFolder, .newFolderFor: "New Folder"
        case .script: "Rename Script"
        case .folder: "Rename Folder"
        }
    }

    private var namingAction: String {
        switch naming {
        case .newScript, .newFolder: "Create"
        case .newFolderFor: "Move"
        case .script, .folder: "Rename"
        }
    }

    private var namingMessage: String {
        switch naming {
        case .newScript(""): "Shortcuts can run it with the Run Lua Script action."
        case .newFolder(""): "Scripts can be moved into it."
        case .newScript(let folder), .newFolder(let folder): "It will be in \(folder)."
        case .newFolderFor(let script): "\((script as NSString).lastPathComponent) moves into it."
        case .script, .folder: "Shortcuts and widgets keep working. Scripts that use the old name need the new one."
        }
    }

    private var deletingMessage: String {
        guard condemned.isFolder else {
            return (condemnsValues ? "The values it has stored are deleted too. " : "") + "You can't undo this."
        }
        let values = condemnsValues ? ", with the values its scripts have stored" : ""
        switch ScriptLibrary.fileCount(inFolder: condemned.path) {
        case 0: return "The folder is empty."
        case 1: return "The file in it is deleted too\(values). You can't undo this."
        case let count: return "The \(count) files in it are deleted too\(values). You can't undo this."
        }
    }

    private func ask(_ question: Naming, suggesting name: String = "") {
        naming = question
        typedName = name
        isNaming = true
    }

    private func askToRename(_ row: ScriptContents.Row) {
        if row.isFolder {
            ask(.folder(row.path), suggesting: row.title)
        } else {
            ask(.script(row.path), suggesting: ScriptLibrary.displayName(row.title))
        }
    }

    private func askToDelete(_ row: ScriptContents.Row) {
        condemned = row
        condemnsValues = ScriptLibrary.hasStoredValues(
            row.isFolder ? contents.scripts.filter { $0.hasPrefix(row.path + "/") } : [row.path])
        isDeleting = true
    }

    /// Zips a folder and offers it to other apps.
    private func share(_ folder: String) {
        Task {
            do {
                // Away from the main thread: there may be videos in it.
                shared = try await Task.detached { try SharedArchive(folder: folder) }.value
            } catch {
                notice = Notice(title: "Could Not Share \(folder)", message: error.localizedDescription)
            }
        }
    }

    // MARK: Changes

    static let template = """
    -- When a shortcut runs this script, shortcuts.input() is the action's
    -- input, and what the script returns is the action's result.
    local input = shortcuts.input()


    """

    /// Does what the name was typed for.
    private func useName() {
        let typed = typedName
        /// What was typed, in `folder`. An empty name stays empty, to be refused.
        func path(in folder: String) -> String {
            typed.allSatisfy { $0.isWhitespace || $0 == "/" } ? "" : folder + "/" + typed
        }
        func parent(_ path: String) -> String { (path as NSString).deletingLastPathComponent }
        switch naming {
        case .newScript(let folder):
            perform {
                let name = try ScriptLibrary.newName(path(in: folder))
                try ScriptLibrary.create(name, text: Self.template)
                setFolder(parent(name), open: true)
                onOpen(name)
            }
        case .newFolder(let folder):
            perform {
                let name = try ScriptLibrary.newFolderName(path(in: folder))
                try ScriptLibrary.createFolder(name)
                setFolder(name, open: true)
            }
        case .newFolderFor(let script):
            performMove {
                let name = try ScriptLibrary.newFolderName(typed)
                try ScriptLibrary.createFolder(name)
                let new = try ScriptLibrary.move(script, toFolder: name)
                setFolder(name, open: true)
                return { $0 == script ? new : $0 }
            }
        case .script(let script):
            performMove {
                let new = try ScriptLibrary.rename(script, to: path(in: parent(script)))
                setFolder(parent(new), open: true)
                return { $0 == script ? new : $0 }
            }
        case .folder(let folder):
            performMove {
                let new = try ScriptLibrary.renameFolder(folder, to: path(in: parent(folder)))
                func renamed(_ path: String) -> String {
                    path == folder || path.hasPrefix(folder + "/") ? new + path.dropFirst(folder.count) : path
                }
                openFolderList = openFolders.map(renamed).sorted().joined(separator: "\n")
                return renamed
            }
        }
    }

    private func move(_ script: String, to folder: String) {
        performMove {
            let new = try ScriptLibrary.move(script, toFolder: folder)
            setFolder(folder, open: true)
            return { $0 == script ? new : $0 }
        }
    }

    /// Shows or hides what is in a folder. Showing it opens the folders it is
    /// in as well.
    private func setFolder(_ folder: String, open: Bool) {
        var folders = openFolders
        if open {
            var path = folder
            while !path.isEmpty {
                folders.insert(path)
                path = (path as NSString).deletingLastPathComponent
            }
        } else {
            folders.remove(folder)
        }
        openFolderList = folders.sorted().joined(separator: "\n")
    }

    /// Changes the folder, then updates the list and shows any problem.
    private func perform(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            notice = Notice(title: "Could Not Do That", message: error.localizedDescription)
        }
        onChange()
    }

    /// Renames or moves scripts, then says which scripts no longer find a
    /// module. `change` returns what gives a script's new name for its old.
    private func performMove(_ change: () throws -> (String) -> String) {
        perform {
            let before = ScriptLibrary.missingModules()
            let newName = try change()
            let known = Dictionary(before.map { (newName($0.key), $0.value) }, uniquingKeysWith: { $1 })
            let lost = ScriptLibrary.missingModules()
                .map { script, modules in (script, modules.subtracting(known[script] ?? [])) }
                .filter { !$0.1.isEmpty }
                .sorted { $0.0 < $1.0 }
            guard !lost.isEmpty else { return }
            let list = lost.map { script, modules in "\(script): \(modules.sorted().joined(separator: ", "))" }
            notice = Notice(title: "Modules Not Found", message: """
                These scripts load modules with require that are no longer where they look:

                \(list.joined(separator: "\n"))

                For a module in a folder, use require "folder.module".
                """)
        }
    }
}
