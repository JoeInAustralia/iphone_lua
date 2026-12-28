#if canImport(SwiftUI)
import LuaRuntime
import SwiftUI

/// Draws a script's interface: its screens in a navigation stack, or tabs of
/// them, with its sheets and dialogs, and its canvas over them.
public struct LuaInterfaceView: View {
    let session: LuaInterfaceSession
    let onClose: (() -> Void)?

    /// - Parameter onClose: Adds a Close button to the first screen, unless
    ///   the script turns it off with `close_button = false`. It stays while
    ///   the script uses touches as triggers, so that nobody is shut in.
    public init(session: LuaInterfaceSession, onClose: (() -> Void)? = nil) {
        self.session = session
        self.onClose = onClose
    }

    public var body: some View {
        ZStack {
            if let base = session.layers.first {
                LayerView(initial: base, session: session, onClose: onClose)
                    .accessibilityHidden(session.canvas.options != nil)
            } else {
                Color.clear
                    .luaDialogs(session)
            }
            if let options = session.canvas.options {
                CanvasScreen(options: options, canvas: session.canvas, touches: session.touches, onClose: onClose)
            }
        }
        .watchingTouches(session.touches)
    }
}

/// The base of the interface or a sheet, with the sheet over it.
private struct LayerView: View {
    /// The layer as it was when presented, for while it slides away.
    let initial: LuaInterfaceLayer
    let session: LuaInterfaceSession
    var onClose: (() -> Void)?

    var body: some View {
        let layer = session.layer(initial.id) ?? initial
        let above = session.layer(above: initial.id)
        content(layer)
            .environment(\.luaTint, tint(of: layer))
            .tint(tint(of: layer))
            .sheet(item: Binding {
                above
            } set: { newValue in
                if newValue == nil, let above { session.dismissSheet(above.id) }
            }) { sheet in
                LayerView(initial: sheet, session: session)
                    .presentationDetents(sheet.size == "medium" ? [.medium, .large] : [.large])
                    .presentationDragIndicator(sheet.size == "medium" ? .visible : .automatic)
                    .interactiveDismissDisabled(sheet.isLocked)
            }
            // A dialog has to come from whatever is on top.
            .modifier(DialogModifier(session: session, isOnTop: session.layers.last?.id == initial.id))
    }

    @ViewBuilder
    private func content(_ layer: LuaInterfaceLayer) -> some View {
        if let tabs = layer.tabs {
            TabsView(tabs: tabs, stacks: layer.stacks, session: session, onClose: onClose)
                .id(tabs.id)
        } else if let root = layer.stacks.first?.first {
            StackView(rootID: root.id, session: session, onClose: onClose)
                .id(root.id)
        } else {
            Color.clear
        }
    }

    /// The tint of the tabs or the first screen; sheets without one take
    /// the base's.
    private func tint(of layer: LuaInterfaceLayer) -> Color? {
        [layer, session.layers.first].lazy.compactMap { $0 }.compactMap { layer in
            colour(layer.tabs?.string("tint")) ?? colour(layer.stacks.first?.first?.string("tint"))
        }.first
    }
}

/// A tab bar, each tab with its own navigation stack.
private struct TabsView: View {
    let tabs: LuaWidget
    let stacks: [[LuaWidget]]
    let session: LuaInterfaceSession
    let onClose: (() -> Void)?
    /// The id of the chosen tab's first screen.
    @State private var selection: Int

    init(tabs: LuaWidget, stacks: [[LuaWidget]], session: LuaInterfaceSession, onClose: (() -> Void)?) {
        self.tabs = tabs
        self.stacks = stacks
        self.session = session
        self.onClose = onClose
        _selection = State(initialValue: Self.selected(tabs, stacks))
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(stacks.compactMap(\.first)) { root in
                StackView(rootID: root.id, session: session, onClose: onClose)
                    .tabItem {
                        Label(root.string("tab_title") ?? root.string("title") ?? "",
                              systemImage: root.string("icon") ?? "circle")
                    }
                    .badge(root.string("badge").map { Text($0) })
                    .tag(root.id)
            }
        }
        .onChange(of: selection) { _, selection in
            guard let index = stacks.firstIndex(where: { $0.first?.id == selection }),
                  Double(index + 1) != tabs.number("value") else { return }
            session.send(.change(tabs.id, .number(Double(index + 1))))
        }
        .onChange(of: tabs.revision) { _, _ in
            selection = Self.selected(tabs, stacks)
        }
    }

    private static func selected(_ tabs: LuaWidget, _ stacks: [[LuaWidget]]) -> Int {
        let index = Int(tabs.number("value") ?? 1) - 1
        return (stacks.indices.contains(index) ? stacks[index] : stacks.first)?.first?.id ?? 0
    }
}

/// Screens in a navigation stack.
private struct StackView: View {
    let rootID: Int
    let session: LuaInterfaceSession
    let onClose: (() -> Void)?

    var body: some View {
        NavigationStack(path: path) {
            root
                .navigationDestination(for: Int.self) { id in
                    PushedScreen(id: id, session: session)
                }
        }
    }

    @ViewBuilder
    private var root: some View {
        if let screen = session.screen(rootID) {
            ScreenView(screen: screen, session: session,
                       onClose: hidesClose(screen) ? nil : onClose)
        } else {
            Color.clear
        }
    }

    private func hidesClose(_ screen: LuaWidget) -> Bool {
        screen.boolean("close_button") == false && !session.touches.isWatching
    }

    /// The ids of the screens above the first.
    private var path: Binding<[Int]> {
        Binding {
            session.stack(startingWith: rootID).dropFirst().map(\.id)
        } set: { newPath in
            session.goBack(toDepth: newPath.count + 1, root: rootID)
        }
    }
}

private struct PushedScreen: View {
    let id: Int
    let session: LuaInterfaceSession

    var body: some View {
        if let screen = session.screen(id) {
            ScreenView(screen: screen, session: session)
        }
    }
}

/// One screen: its title, its toolbars and its widgets, top to bottom.
struct ScreenView: View {
    let screen: LuaWidget
    let session: LuaInterfaceSession
    var onClose: (() -> Void)?

    var body: some View {
        content
            .touchRegion(.content, session.touches)
            .navigationTitle(screen.string("title") ?? "")
            #if os(iOS)
            .navigationBarTitleDisplayMode(screen.boolean("large_title") == true ? .large : .inline)
            #endif
            .toolbar { toolbar }
            .modifier(Search(screen: screen, session: session))
            .modifier(Refresh(screen: screen, session: session))
            .modifier(Tint(name: screen.string("tint")))
    }

    @ViewBuilder
    private var content: some View {
        let widgets = screen.children.filter { $0.type != "toolbar" }
        let visible = widgets.filter { $0.boolean("hidden") != true }
        if visible.count == 1, let only = visible.first, Self.fillsScreen(only) {
            WidgetView(widget: only, session: session)
                .environment(\.luaFillsScreen, true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(ScreenBackground(colour: colour(screen.string("background"))))
        } else {
            ScrollView {
                VStack(alignment: horizontalAlignment(screen.string("align")),
                       spacing: screen.number("spacing").map { CGFloat($0) } ?? 12) {
                    ForEach(widgets) { child in
                        WidgetView(widget: child, session: session)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: horizontalAlignment(screen.string("align")),
                                                                 vertical: .top))
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(CommonModifiers(widget: screen))
        }
    }

    /// Whether the widget, alone on the screen, takes all of it.
    private static func fillsScreen(_ widget: LuaWidget) -> Bool {
        switch widget.type {
        case "form", "list", "empty": return true
        case "map", "webview", "canvas": return widget.number("height") == nil
        default: return false
        }
    }

    // MARK: Toolbars

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let onClose {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: onClose) {
                    Label("Close", systemImage: "xmark")
                }
                .accessibilityIdentifier("closeInterface")
            }
        }
        let leading = items("leading")
        if !leading.isEmpty {
            ToolbarItemGroup(placement: Self.leadingPlacement) {
                ForEach(leading) { ToolbarWidget(widget: $0, session: session) }
            }
        }
        let trailing = items("trailing")
        if !trailing.isEmpty {
            ToolbarItemGroup(placement: .primaryAction) {
                ForEach(trailing) { ToolbarWidget(widget: $0, session: session) }
            }
        }
        #if os(iOS)
        let bottom = items("bottom")
        if !bottom.isEmpty {
            ToolbarItem(placement: .bottomBar) {
                HStack(spacing: 20) {
                    ForEach(bottom) { ToolbarWidget(widget: $0, session: session) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        #endif
    }

    private static var leadingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    private func items(_ place: String) -> [LuaWidget] {
        screen.children
            .filter { $0.type == "toolbar" && $0.boolean("hidden") != true && ($0.string("place") ?? "trailing") == place }
            .flatMap(\.children)
            .filter { $0.boolean("hidden") != true }
    }
}

/// A button, menu or text in a toolbar.
private struct ToolbarWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        switch widget.type {
        case "button":
            let style = widget.string("style")
            Button(role: style == "destructive" ? .destructive : nil) {
                session.send(.tap(widget.id))
            } label: {
                ButtonLabel(widget: widget)
                    .fontWeight(style == "prominent" ? .semibold : nil)
            }
            .disabled(widget.boolean("enabled") == false)
            .modifier(Tint(name: widget.string("colour")))
        case "spacer":
            Spacer(minLength: 0)
        default:
            WidgetView(widget: widget, session: session)
        }
    }
}

// MARK: - Screen behaviour

/// A search field under the title, when the screen has `on_search`.
private struct Search: ViewModifier {
    let screen: LuaWidget
    let session: LuaInterfaceSession
    @State private var text = ""

    func body(content: Content) -> some View {
        if screen.has("on_search") {
            content
                .searchable(text: $text, placement: Self.placement,
                            prompt: Text(screen.string("search_placeholder") ?? "Search"))
                .onChange(of: text) { _, text in
                    session.send(.search(screen.id, text))
                }
        } else {
            content
        }
    }

    private static var placement: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .always)
        #else
        .automatic
        #endif
    }
}

/// Pull to refresh, when the screen has `on_refresh`.
private struct Refresh: ViewModifier {
    let screen: LuaWidget
    let session: LuaInterfaceSession

    func body(content: Content) -> some View {
        if screen.has("on_refresh") {
            content.refreshable { await session.refresh(screen.id) }
        } else {
            content
        }
    }
}

/// A form's or list's own background gives way to the screen's.
private struct ScreenBackground: ViewModifier {
    let colour: Color?

    func body(content: Content) -> some View {
        if let colour {
            content.scrollContentBackground(.hidden).background(colour)
        } else {
            content
        }
    }
}

// MARK: - Dialogs

extension View {
    /// Presents the session's dialogs (`ui.alert`, `ui.confirm`,
    /// `ui.prompt`). `LuaInterfaceView` does this itself; use it where a
    /// script may ask questions without showing a screen.
    public func luaDialogs(_ session: LuaInterfaceSession) -> some View {
        modifier(DialogModifier(session: session, isOnTop: true))
    }
}

private struct DialogModifier: ViewModifier {
    let session: LuaInterfaceSession
    /// Whether nothing covers the view, so that it can present a dialog.
    let isOnTop: Bool
    @State private var text = ""

    func body(content: Content) -> some View {
        let dialog = session.dialog
        content
            .background { PanelAnchor(session: session) }
            .alert(dialog?.title ?? "", isPresented: Binding {
                isOnTop && session.dialog != nil
            } set: { presented in
                if !presented, isOnTop, session.dialog != nil {
                    session.answer(LuaDialogResponse(button: 1))
                }
            }, presenting: dialog) { dialog in
                if dialog.kind == .prompt {
                    if dialog.isSecret {
                        SecureField(dialog.placeholder, text: $text)
                    } else {
                        TextField(dialog.placeholder, text: $text)
                    }
                }
                ForEach(Array(dialog.buttons.enumerated()), id: \.offset) { index, title in
                    Button(title, role: role(dialog, index)) {
                        session.answer(LuaDialogResponse(button: index + 1,
                                                         text: dialog.kind == .prompt ? text : nil))
                    }
                }
            } message: { dialog in
                if let message = dialog.message {
                    Text(message)
                }
            }
            .onChange(of: dialog) { _, dialog in
                text = dialog?.text ?? ""
            }
    }

    private func role(_ dialog: LuaDialog, _ index: Int) -> ButtonRole? {
        if dialog.kind != .alert && index == 0 { return .cancel }
        if dialog.kind == .confirm, index == 1,
           ["delete", "remove", "erase", "discard"].contains(where: dialog.buttons[1].lowercased().contains) {
            return .destructive
        }
        return nil
    }
}
#endif
