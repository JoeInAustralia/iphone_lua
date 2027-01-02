import Foundation
import LuaHomeWidget
import LuaRuntime

/// The folder that the app and its widget extension share: the app group's.
/// It holds what widgets show, a copy of the scripts and the values of the
/// `storage` library.
enum SharedFolder {
    private static let groupName = Bundle.main.object(forInfoDictionaryKey: "LuaAppGroup") as? String

    /// The app group's folder, or `nil` when the app was signed without it.
    /// The group's name comes from the build settings (Config/Signing.xcconfig).
    private static let group: URL? = {
        guard let name = groupName else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name)
    }()

    private static let base = group ?? URL.applicationSupportDirectory.appending(path: "Shared")

    /// The copy of the scripts that the extension runs. The scripts
    /// themselves are in the app's Documents folder (`ScriptLibrary`).
    static let scripts = base.appending(path: "Scripts")

    /// What each script's widgets show.
    static let widgets = HomeWidgetStore(directory: base.appending(path: "Widgets"))

    /// Where scripts went that were renamed or moved to another folder.
    static let moves = ScriptMoves(file: base.appending(path: "moves.json"))

    /// The values of the `storage` library.
    static let storage = ScriptStorage(directory: base.appending(path: "Storage"), shared: sharedValues)

    /// Those that all scripts share: every value from before scripts had
    /// their own. Before there were widgets the app kept them in its own
    /// folder; the first use copies them here.
    private static let sharedValues: URL = {
        let shared = base.appending(path: "storage.json")
        #if !WIDGET_EXTENSION
        let old = URL.applicationSupportDirectory.appending(path: "storage.json")
        guard group != nil else { return old }
        do {
            try SharedStorage.adopt(from: old, to: shared)
        } catch {
            return old  // tried again the next time the app starts
        }
        #endif
        return shared
    }()

    /// The passwords and keys of the `secrets` library, in the keychain. An
    /// app group is also a group for sharing keychain items.
    static let secrets = LuaKeychainSecrets(service: "secrets", accessGroup: groupName)

    /// The hubs that scripts control with `smart_home`. Their keys are in the
    /// keychain too, so the widget extension can use them.
    static let smartHomes: LuaSmartHomes = {
        let store = LuaKeychainSecrets(service: "smart_homes", accessGroup: groupName)
        #if targetEnvironment(simulator)
        let hub = LuaSimulatedHub()
        return LuaSmartHomes(store: store, http: hub, network: hub)
        #else
        return LuaSmartHomes(store: store)
        #endif
    }()

    /// Shows that an address the app is asked to open is from its widgets
    /// (see `HomeWidgetLink`).
    static let linkKey: String = {
        let file = base.appending(path: "link-key")
        if let key = try? String(contentsOf: file, encoding: .utf8), !key.isEmpty { return key }
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        // The app and the extension may both try: the first one's key stays.
        try? Data(UUID().uuidString.utf8).write(to: file, options: .withoutOverwriting)
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }()
}
