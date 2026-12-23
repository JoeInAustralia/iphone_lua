#if canImport(SwiftUI)
import LuaRuntime
import SwiftUI

/// Draws the contents of a Home Screen widget. Unlike `LuaInterfaceView`, it
/// has no running script behind it: `button` makes the control for each
/// button, from its action and its label.
public struct LuaHomeWidgetView<Control: View>: View {
    private let contents: LuaWidget
    private let button: (_ action: String, _ label: AnyView) -> Control

    public init(_ contents: LuaWidget, @ViewBuilder button: @escaping (_ action: String, _ label: AnyView) -> Control) {
        self.contents = contents
        self.button = button
    }

    public var body: some View {
        HomeWidgetPart(widget: contents, button: button)
            // Text shrinks a little before it is cut off.
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: Alignment(horizontal: contents.type == "hstack" ? .leading
                                            : horizontalAlignment(contents.string("align")),
                                        vertical: .center))
    }

    /// A colour as scripts name it: `"red"` or `"#FF8800"`.
    public static func colour(named name: String?) -> Color? {
        LuaInterface.colour(name)
    }
}

/// One `ui` widget of the contents, with those inside it.
private struct HomeWidgetPart<Control: View>: View {
    let widget: LuaWidget
    let button: (String, AnyView) -> Control

    var body: some View {
        if widget.boolean("hidden") != true {
            content
                .modifier(CommonModifiers(widget: widget))
        }
    }

    private var spacing: CGFloat? {
        widget.number("spacing").map { CGFloat($0) }
    }

    private var children: some View {
        ForEach(widget.children) { HomeWidgetPart(widget: $0, button: button) }
    }

    @ViewBuilder
    private var content: some View {
        switch widget.type {
        case "vstack":
            VStack(alignment: horizontalAlignment(widget.string("align")), spacing: spacing) { children }
        case "hstack":
            HStack(alignment: verticalAlignment(widget.string("align")), spacing: spacing) { children }
        case "card":
            VStack(alignment: horizontalAlignment(widget.string("align")), spacing: spacing ?? 4) { children }
                .frame(maxWidth: .infinity, alignment: Alignment(
                    horizontal: horizontalAlignment(widget.string("align")), vertical: .center))
                .padding(10)
                .background(colour(widget.string("background")) ?? Color.gray.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: widget.number("corner_radius").map { CGFloat($0) } ?? 10))
        case "label":
            LabelWidget(widget: widget)
        case "row":
            RowView(item: LuaWidgetItem(title: widget.string("title") ?? "", subtitle: widget.string("subtitle"),
                                        detail: widget.string("detail"), icon: widget.string("icon"),
                                        colour: widget.string("colour")),
                    chevron: widget.boolean("chevron") ?? false, onTap: nil)
        case "button":
            styledButton
        case "image":
            ImageWidget(widget: widget, fileDirectory: nil)
        case "progress":
            ProgressView(value: min(max(widget.number("value") ?? 0, 0), 1)) {
                if let title = widget.string("title") { Text(title) }
            }
        case "spacer":
            Spacer(minLength: 0)
        case "divider":
            Divider()
        default:
            EmptyView()  // the 'widgets' library refuses others
        }
    }

    @ViewBuilder
    private var styledButton: some View {
        let label = ButtonLabel(widget: widget)
            .frame(maxWidth: widget.boolean("grow") == true ? .infinity : nil)
        let control = button(widget.string("action") ?? "", AnyView(label))
            .controlSize(widget.string("size") == "small" ? .small : widget.string("size") == "large" ? .large : .regular)
        switch widget.string("style") {
        case "plain": control.buttonStyle(.plain)
        case "prominent": control.buttonStyle(.borderedProminent)
        case "destructive": control.buttonStyle(.bordered).tint(.red)
        default: control.buttonStyle(.bordered)
        }
    }
}
#endif
