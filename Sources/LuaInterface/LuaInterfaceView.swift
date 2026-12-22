#if canImport(SwiftUI)
import LuaRuntime
import SwiftUI

/// Draws a script's interface: its screens in a navigation stack, or its
/// canvas, with its dialogs.
public struct LuaInterfaceView: View {
    let session: LuaInterfaceSession
    let onClose: (() -> Void)?

    /// - Parameter onClose: Adds a Close button to the first screen.
    public init(session: LuaInterfaceSession, onClose: (() -> Void)? = nil) {
        self.session = session
        self.onClose = onClose
    }

    public var body: some View {
        ZStack {
            if session.canvas.options == nil || !session.screens.isEmpty {
                screens
                    .accessibilityHidden(session.canvas.options != nil)
            }
            if let options = session.canvas.options {
                CanvasScreen(options: options, canvas: session.canvas, onClose: onClose)
            }
        }
        .luaDialogs(session)
    }

    private var screens: some View {
        NavigationStack(path: path) {
            Group {
                if let root = session.screens.first {
                    ScreenView(screen: root, session: session)
                } else {
                    Color.clear
                }
            }
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", action: onClose)
                            .accessibilityIdentifier("closeInterface")
                    }
                }
            }
            .navigationDestination(for: Int.self) { id in
                if let screen = session.screens.first(where: { $0.id == id }) {
                    ScreenView(screen: screen, session: session)
                }
            }
        }
    }

    /// The ids of the screens above the first.
    private var path: Binding<[Int]> {
        Binding {
            session.screens.dropFirst().map(\.id)
        } set: { newPath in
            if newPath.count + 1 < session.screens.count {
                session.goBack(toDepth: newPath.count + 1)
            }
        }
    }
}

/// One screen: its title and its widgets, top to bottom.
struct ScreenView: View {
    let screen: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        content
            .navigationTitle(screen.string("title") ?? "")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }

    @ViewBuilder
    private var content: some View {
        let visible = screen.children.filter { $0.boolean("hidden") != true }
        if visible.count == 1, let only = visible.first, ["form", "list"].contains(only.type) {
            WidgetView(widget: only, session: session)
        } else {
            ScrollView {
                VStack(alignment: horizontalAlignment(screen.string("align")),
                       spacing: screen.number("spacing").map { CGFloat($0) } ?? 12) {
                    ForEach(screen.children) { child in
                        WidgetView(widget: child, session: session)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: horizontalAlignment(screen.string("align")),
                                                                 vertical: .top))
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(CommonModifiers(widget: screen, session: session))
        }
    }
}

// MARK: - Dialogs

extension View {
    /// Presents the session's dialogs (`ui.alert`, `ui.confirm`,
    /// `ui.prompt`). `LuaInterfaceView` does this itself; use it where a
    /// script may ask questions without showing a screen.
    public func luaDialogs(_ session: LuaInterfaceSession) -> some View {
        modifier(DialogModifier(session: session))
    }
}

private struct DialogModifier: ViewModifier {
    let session: LuaInterfaceSession
    @State private var text = ""

    func body(content: Content) -> some View {
        let dialog = session.dialog
        content
            .alert(dialog?.title ?? "", isPresented: Binding {
                session.dialog != nil
            } set: { presented in
                if !presented, session.dialog != nil {
                    session.answer(LuaDialogResponse(button: 1))
                }
            }, presenting: dialog) { dialog in
                if dialog.kind == .prompt {
                    TextField(dialog.placeholder, text: $text)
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
