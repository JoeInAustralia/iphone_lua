import AppIntents
import LuaHomeWidget
import LuaInterface
import LuaRuntime
import SwiftUI
import WidgetKit

@main
struct LuaWidgets: WidgetBundle {
    var body: some Widget {
        ScriptWidget()
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { TimerActivity() }
        #endif
    }
}

/// A widget filled by one of the scripts.
struct ScriptWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "LuaScript", intent: ChooseScriptIntent.self, provider: ScriptTimeline()) { entry in
            ScriptWidgetView(entry: entry)
        }
        .configurationDisplayName("Lua Script")
        .description("Shows what a script gives to widgets.show.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Choosing the script

/// A script, as Edit Widget lists it.
struct WidgetScript: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Script"
    static var defaultQuery = WidgetScriptQuery()

    /// The script's name in the scripts folder when it was chosen.
    var id: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(SharedFolder.moves.current(id, in: SharedFolder.scripts))")
    }
}

struct WidgetScriptQuery: EntityStringQuery {
    /// Scripts that have filled a widget come first.
    private var names: [String] {
        let all = ScriptMirror.scripts(in: SharedFolder.scripts)
        let used = SharedFolder.widgets.records().filter { !$0.entries.isEmpty }.map(\.script)
        return used.filter(all.contains) + all.filter { !used.contains($0) }
    }

    func entities(for identifiers: [String]) async throws -> [WidgetScript] {
        // Even scripts that are gone: the widget says so.
        identifiers.map(WidgetScript.init)
    }

    func suggestedEntities() async throws -> [WidgetScript] {
        names.map(WidgetScript.init)
    }

    func entities(matching string: String) async throws -> [WidgetScript] {
        names.filter { $0.localizedCaseInsensitiveContains(string) }.map(WidgetScript.init)
    }
}

struct ChooseScriptIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose Script"
    static var description = IntentDescription("Chooses the script that fills the widget.")

    @Parameter(title: "Script")
    var script: WidgetScript?
}

// MARK: - Timeline

struct ScriptEntry: TimelineEntry {
    enum Content {
        case contents(LuaHomeWidgetEntry)
        case message(String)
    }

    var date: Date
    var script: String?
    var content: Content
}

struct ScriptTimeline: AppIntentTimelineProvider {
    /// iOS keeps a drawing of every entry, so give it some at a time.
    private static let maximumEntries = 50

    private static let runner = HomeWidgetRunner(store: SharedFolder.widgets, scriptsDirectory: SharedFolder.scripts,
                                                 storage: SharedFolder.storage,
                                                 secrets: SharedFolder.secrets,
                                                 smartHomes: SharedFolder.smartHomes)

    func placeholder(in context: Context) -> ScriptEntry {
        ScriptEntry(date: Date(), content: .message("Lua"))
    }

    func snapshot(for configuration: ChooseScriptIntent, in context: Context) async -> ScriptEntry {
        let script = script(for: configuration)
        let record = script.flatMap(SharedFolder.widgets.record)
        return entries(record, script: script, from: Date())[0]
    }

    func timeline(for configuration: ChooseScriptIntent, in context: Context) async -> Timeline<ScriptEntry> {
        guard let script = script(for: configuration) else {
            return Timeline(entries: entries(nil, script: nil, from: Date()), policy: .never)
        }
        let record = await Self.runner.record(for: script)
        let all = entries(record, script: script, from: Date())
        let some = Array(all.prefix(Self.maximumEntries))
        var next = record?.nextRefresh ?? Date(timeIntervalSinceNow: HomeWidgetStore.retryDelay)
        if some.count < all.count, let last = some.last { next = min(next, last.date) }
        return Timeline(entries: some, policy: .after(next))
    }

    /// The chosen script, or else the last one that filled a widget.
    private func script(for configuration: ChooseScriptIntent) -> String? {
        configuration.script.map { SharedFolder.moves.current($0.id, in: SharedFolder.scripts) }
            ?? SharedFolder.widgets.records().first { !$0.entries.isEmpty }?.script
    }

    /// What to show from `now` on; never empty.
    private func entries(_ record: HomeWidgetRecord?, script: String?, from now: Date) -> [ScriptEntry] {
        guard let script else {
            return [ScriptEntry(date: now, content: .message("Run a script that calls widgets.show. "
                                                             + "Then touch and hold here, and choose Edit Widget."))]
        }
        let timeline = record?.timeline(from: now) ?? []
        if let problem = record?.problem, record?.showsProblem == true || timeline.isEmpty {
            return [ScriptEntry(date: now, script: script, content: .message(problem))]
        }
        guard !timeline.isEmpty else {
            return [ScriptEntry(date: now, script: script, content: .message("\(script) has not shown anything yet."))]
        }
        return timeline.map { ScriptEntry(date: $0.date, script: script, content: .contents($0.entry)) }
    }
}

// MARK: - Drawing

struct ScriptWidgetView: View {
    let entry: ScriptEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .containerBackground(for: .widget) { background }
            .widgetURL(link)
    }

    @ViewBuilder
    private var content: some View {
        switch entry.content {
        case .contents(let contents):
            if let widget = contents.contents(for: size) {
                LuaHomeWidgetView(widget) { action, label in
                    Button(intent: WidgetActionIntent(script: entry.script ?? "", action: action)) { label }
                }
            }
        case .message(let message):
            VStack(alignment: .leading, spacing: 4) {
                Label(entry.script ?? "Lua", systemImage: "curlybraces")
                    .font(.caption.bold())
                    .lineLimit(1)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private var size: LuaHomeWidgetSize {
        switch family {
        case .systemSmall: return .small
        case .systemMedium: return .medium
        default: return .large
        }
    }

    private var background: Color {
        if case .contents(let contents) = entry.content,
           let color = LuaHomeWidgetView<EmptyView>.color(named: contents.background) {
            return color
        }
        return Color(uiColor: .systemBackground)
    }

    private var link: URL? {
        guard let script = entry.script else { return nil }
        var tap: String?
        if case .contents(let contents) = entry.content { tap = contents.tap }
        return HomeWidgetLink(tap: tap, script: script).url(scheme: "luaeditor", key: SharedFolder.linkKey)
    }
}
