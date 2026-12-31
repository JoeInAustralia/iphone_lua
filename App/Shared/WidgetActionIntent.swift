import AppIntents

/// What a button in a widget does: runs the widget's script, which gets the
/// button's action as the `button` of `app.event`.
///
/// It conforms to `LiveActivityIntent` because iOS performs those in the
/// app's process, in the background, and other widget intents in the
/// extension's. In the app, the script can change files and use everything
/// it can when a shortcut runs it. iOS reloads the widget afterwards.
struct WidgetActionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Run a Widget Button"
    static var isDiscoverable = false

    @Parameter(title: "Script")
    var script: String

    @Parameter(title: "Action")
    var action: String

    init() {}

    init(script: String, action: String) {
        self.script = script
        self.action = action
    }

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await HomeWidgets.runAction(action, of: script)
        #endif
        return .result()
    }
}
