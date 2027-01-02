import LuaHomeWidget
import LuaRuntime
import SwiftUI

/// The app's screens: the list of scripts, which it opens on, and the editor
/// of the script tapped there. Going back closes the script.
struct ContentView: View {
    /// The open script, if any.
    @State private var path = ContentView.initialPath()
    @State private var contents = ScriptContents()
    /// The scripts whose names Siri was last told.
    @State private var namesForSiri: [String]?
    @State private var settings = EditorSettings()
    @State private var openProblem: String?
    /// Scripts from other apps that are still to be added.
    @State private var arrivals: [Arrival] = []
    /// What went wrong with some, to say after any questions.
    @State private var arrivalProblems: [String] = []
    /// The arrival that the user is asked about.
    @State private var conflict: Conflict?
    /// The zipped folder that the user is asked about, and again until its
    /// screen has gone.
    @State private var offered: FolderImport?
    @State private var lastOffered: FolderImport?
    /// Whether an archive is being unpacked.
    @State private var isUnpacking = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack(path: $path) {
            ScriptsView(contents: contents, onOpen: open, onImport: { urls in
                Task { await add(urls, opening: false) }
            }, onChange: reload)
                .navigationDestination(for: OpenScript.self) { script in
                    EditorView(script: script, settings: settings)
                        // A widget can replace the open script with another.
                        .id(ObjectIdentifier(script))
                }
        }
        .onChange(of: path) { old, new in
            for script in old where !new.contains(script) { script.close() }
            reload()
        }
        .onChange(of: path, initial: true) {
            ScriptRequests.shared.openScript = path.first?.name
            ScriptRequests.shared.runner = path.first?.runner
        }
        // The Files app and shortcuts can change the folder meanwhile.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                #if canImport(AlarmKit)
                if #available(iOS 26.0, *) { RingingTimers.shared.watch() }
                #endif
                reload()
                runRequested()
                passSignalOn()
            }
        }
        .onChange(of: ScriptRequests.shared.pending, initial: true) { runRequested() }
        .onChange(of: ScriptRequests.shared.signal) { passSignalOn() }
        .onAppear {
            ScriptLibrary.createSampleOnFirstLaunch()
            reload()
        }
        .task { await receiveTestFile() }
        .onOpenURL { url in
            if url.isFileURL {
                Task { await receive(url) }
                return
            }
            if ShortcutLauncher.shared.handle(url) { return }
            if let link = HomeWidgetLink(url, scheme: ShortcutLauncher.scheme, key: SharedFolder.linkKey) {
                follow(link)
            }
        }
        .overlay {
            if isUnpacking {
                ProgressView("Opening the archive")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .sheet(item: $offered, onDismiss: folderSettled) { folder in
            FolderImportView(folder: folder) { choice in
                settle(folder, choice)
            }
        }
        .alert("Could Not Open the Script", isPresented: Binding {
            openProblem != nil
        } set: { if !$0 { openProblem = nil } }) {
            Button("OK") {}
        } message: {
            Text(openProblem ?? "")
        }
        .alert("Replace \(conflict?.existing ?? "")?", isPresented: Binding {
            conflict != nil
        } set: { if !$0 { conflict = nil } }, presenting: conflict) { conflict in
            Button("Keep Both") {
                settle(conflict) { try conflict.arrival.script.add() }
            }
            Button("Replace", role: .destructive) {
                settle(conflict) {
                    try ScriptLibrary.create(conflict.existing, text: conflict.arrival.script.text)
                    return conflict.existing
                }
            }
            Button("Cancel", role: .cancel) {
                settle(conflict) { nil }
            }
        } message: { conflict in
            Text(conflict.message)
        }
    }

    /// UI tests start in the editor, with a known program.
    private static func initialPath() -> [OpenScript] {
        guard let source = ProcessInfo.processInfo.environment["LUA_EDITOR_SOURCE"] else { return [] }
        return [OpenScript("main.lua", text: source)]
    }

    /// UI tests cannot hand the app a file, so they give its name and text.
    private func receiveTestFile() async {
        let environment = ProcessInfo.processInfo.environment
        guard let text = environment["LUA_EDITOR_IMPORT"], let name = environment["LUA_EDITOR_IMPORT_NAME"] else { return }
        let file = FileManager.default.temporaryDirectory.appending(path: name)
        // Archives come as Base64.
        let data = FolderImport.isArchive(file) ? Data(base64Encoded: text) : Data(text.utf8)
        try? data?.write(to: file)
        await receive(file)
    }

    private func reload() {
        contents = ScriptLibrary.contents()
        HomeWidgets.shareScripts()
        if namesForSiri != contents.scripts {
            namesForSiri = contents.scripts
            LuaShortcuts.updateAppShortcutParameters()
        }
    }

    private func open(_ name: String) {
        guard path.isEmpty else { return }
        do {
            path = [try OpenScript(name)]
        } catch {
            openProblem = error.localizedDescription
            reload()
        }
    }

    // MARK: Scripts from other apps

    private enum Arrival {
        case script(ScriptArrival)
        case folder(FolderImport)
    }

    private struct ScriptArrival {
        var script: ScriptImport
        /// Whether to show it in the editor once it is added.
        var opens: Bool
    }

    private struct Conflict {
        var arrival: ScriptArrival
        /// The user's own script that has other contents.
        var existing: String

        /// For a module, which version is which.
        private var versions: String {
            guard let new = arrival.script.module?.version,
                  let old = ScriptLibrary.module(in: existing)?.version else { return "" }
            return new == old ? " Both say that they are version \(new)." : " Yours is version \(old), this is version \(new)."
        }

        var message: String {
            let name = arrival.script.name
            let reason = existing == name ? "You already have a different script with this name."
                : "You already have a different \(name), which is now \(existing)."
            return reason + versions + " If you replace it, shortcuts and widgets that use it run the new one."
        }
    }

    /// Opens a file that another app gives, as one attached to a message.
    private func receive(_ url: URL) async {
        // The Files app can also open the user's own scripts.
        if !FolderImport.isArchive(url), let name = ScriptLibrary.path(of: url),
           !ScriptImport.isInboxCopy(url), ScriptLibrary.exists(name) {
            show(name)
            return
        }
        await add([url], opening: true)
    }

    /// Adds scripts and zipped folders to the user's. Nothing is replaced
    /// without asking, and nothing runs.
    private func add(_ urls: [URL], opening: Bool) async {
        for url in urls {
            do {
                // Away from the main thread: the file may come from iCloud.
                if FolderImport.isArchive(url) {
                    isUnpacking = true
                    arrivals.append(.folder(try await Task.detached { try FolderImport(contentsOf: url) }.value))
                } else {
                    let script = try await Task.detached { try ScriptImport(contentsOf: url) }.value
                    arrivals.append(.script(ScriptArrival(script: script, opens: opening)))
                }
            } catch {
                arrivalProblems.append(error.localizedDescription)
            }
            isUnpacking = false
        }
        if !path.isEmpty {
            // Saves the open script, and closes an interface that would
            // hide the question.
            path = []
            try? await Task.sleep(for: .seconds(0.7))
        }
        addArrivals()
    }

    /// Adds the arrivals up to one that needs a question. After the last,
    /// says what went wrong or else opens `added`, the last one added.
    private func addArrivals(after added: String? = nil) {
        guard conflict == nil, lastOffered == nil else { return }
        var added = added
        while !arrivals.isEmpty {
            let arrival: ScriptArrival
            switch arrivals.removeFirst() {
            case .script(let script):
                arrival = script
            case .folder(let folder):
                if folder.isPresent {
                    ScriptsView.reveal(folder.name)
                    folder.discard()
                    continue
                }
                lastOffered = folder
                offered = folder
                reload()
                return
            }
            let existing = arrival.script.existing
            if let existing, (try? ScriptLibrary.source(of: existing)) != arrival.script.text {
                conflict = Conflict(arrival: arrival, existing: existing)
                reload()
                return
            }
            do {
                let name = try existing ?? arrival.script.add()
                if arrival.opens { added = name }
            } catch {
                arrivalProblems.append(error.localizedDescription)
            }
        }
        reload()
        if !arrivalProblems.isEmpty {
            openProblem = arrivalProblems.joined(separator: "\n")
            arrivalProblems = []
        } else if let added {
            show(added)
        }
    }

    /// Does what the user chose, and goes on with the other arrivals.
    private func settle(_ conflict: Conflict, _ choice: () throws -> String?) {
        var name: String?
        do {
            name = try choice()
        } catch {
            arrivalProblems.append(error.localizedDescription)
        }
        reload()
        let added = conflict.arrival.opens ? name : nil
        Task {
            // The next alert or screen has to wait for this one to go.
            try? await Task.sleep(for: .seconds(0.6))
            addArrivals(after: added)
        }
    }

    /// Adds the folder, if that is what the user chose, and closes the
    /// question.
    private func settle(_ folder: FolderImport, _ choice: FolderImportView.Choice?) {
        do {
            switch choice {
            case .add: ScriptsView.reveal(try folder.add())
            case .replace: ScriptsView.reveal(try folder.replace())
            case nil: break
            }
        } catch {
            arrivalProblems.append(error.localizedDescription)
        }
        reload()
        offered = nil
    }

    /// Goes on with the other arrivals once the question has gone, which the
    /// user may also have swiped away.
    private func folderSettled() {
        lastOffered?.discard()
        lastOffered = nil
        addArrivals()
    }

    /// Does what tapping a widget asks for.
    private func follow(_ link: HomeWidgetLink) {
        switch link {
        case .visit(let address):
            openURL(address)
        case .open(let name):
            show(name)
        case .run(let name):
            let tapped = Date()
            Task { await run(name, execution: LuaExecution(.tap, isOnScreen: true, date: tapped)) }
        }
    }

    /// Runs the script that Siri, a shortcut, a notification or a timer asked for, once the app is in
    /// front: until then iOS refuses it HomeKit and the microphone.
    private func runRequested() {
        guard scenePhase == .active, let request = ScriptRequests.shared.pending else { return }
        ScriptRequests.shared.pending = nil
        if let action = request.action {
            // A script that waits for it goes on; any other starts anew.
            if let script = path.first, script.name == request.script, script.runner.isListening(for: action.signal) {
                script.runner.signal(action.signal, fields: action.fields)
            } else {
                Task { await run(request.script, execution: LuaExecution(action, isOnScreen: true, date: request.date)) }
            }
        } else if request.runs {
            Task { await run(request.script, input: request.input, execution: LuaExecution(.shortcut, date: request.date)) }
        } else {
            show(request.script)
        }
    }

    /// Gives Siri's signal to the running script, once the app is in front
    /// and the script can use the camera and the microphone again.
    private func passSignalOn() {
        guard scenePhase == .active, let signal = ScriptRequests.shared.signal else { return }
        ScriptRequests.shared.signal = nil
        path.first?.runner.signal(signal)
    }

    /// Opens the script `name` and runs it. If it is running already it goes
    /// on, unless there is input for it or something was tapped.
    private func run(_ name: String, input: String? = nil, execution: LuaExecution) async {
        if input != nil || execution.action != nil, path.first?.runner.isRunning == true {
            path = []
            try? await Task.sleep(for: .seconds(0.7))
        }
        let wasOpen = path.first?.name == ScriptLibrary.current(name)
        guard let script = show(name) else { return }
        // Its interface cannot slide up while the editor slides in.
        if !wasOpen { try? await Task.sleep(for: .seconds(0.7)) }
        if path.first === script { script.run(input: input, execution: execution) }
    }

    /// Opens the script `name` in place of any other, unless it is open.
    @discardableResult
    private func show(_ name: String) -> OpenScript? {
        // A widget may know it by the name it had before.
        let name = ScriptLibrary.current(name)
        if let script = path.first, script.name == name { return script }
        do {
            let script = try OpenScript(name)
            path = [script]
            return script
        } catch {
            openProblem = error.localizedDescription
            return nil
        }
    }
}

#Preview {
    ContentView()
}
