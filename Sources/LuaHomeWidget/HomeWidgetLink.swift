import Foundation

/// The address a widget opens when it is tapped:
/// `luaeditor://widget/run?target=tasks.lua&key=...`.
///
/// Any app or web page can open the app's addresses, so running a script
/// takes the key, which only the app and its extension know. Without it the
/// link opens the script but does not run it.
public enum HomeWidgetLink: Equatable, Sendable {
    /// Shows a script in the editor.
    case open(String)
    /// Opens a script and runs it.
    case run(String)
    /// Opens a web address, or another app's.
    case visit(URL)

    /// What a widget of `script` opens when its entry says `tap`.
    public init(tap: String?, script: String) {
        guard let tap else {
            self = .open(script)
            return
        }
        if tap.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:", options: .regularExpression) != nil, let url = URL(string: tap) {
            self = .visit(url)
        } else {
            self = .run(tap.lowercased().hasSuffix(".lua") ? tap : tap + ".lua")
        }
    }

    public func url(scheme: String, key: String) -> URL {
        let (verb, target): (String, String)
        switch self {
        case .open(let script): (verb, target) = ("open", script)
        case .run(let script): (verb, target) = ("run", script)
        case .visit(let url): (verb, target) = ("visit", url.absoluteString)
        }
        var components = URLComponents()
        components.scheme = scheme
        components.host = "widget"
        components.path = "/" + verb
        components.queryItems = [URLQueryItem(name: "target", value: target), URLQueryItem(name: "key", value: key)]
        return components.url!
    }

    /// Reads an address made by `url(scheme:key:)`; `nil` for others.
    public init?(_ url: URL, scheme: String, key: String) {
        guard url.scheme == scheme, url.host == "widget",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let target = items.first(where: { $0.name == "target" })?.value, !target.isEmpty else { return nil }
        let isTrusted = !key.isEmpty && items.first(where: { $0.name == "key" })?.value == key
        switch url.path {
        case "/open": self = .open(target)
        case "/run": self = isTrusted ? .run(target) : .open(target)
        case "/visit":
            guard isTrusted, let address = URL(string: target) else { return nil }
            self = .visit(address)
        default: return nil
        }
    }
}
