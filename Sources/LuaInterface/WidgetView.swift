#if canImport(SwiftUI)
import LuaRuntime
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Draws one widget, and the widgets inside it.
struct WidgetView: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        if widget.boolean("hidden") != true {
            if isControl {
                content
                    .modifier(CommonModifiers(widget: widget))
                    .touchRegion(.control, session.touches)
            } else {
                content
                    .modifier(CommonModifiers(widget: widget))
            }
        }
    }

    /// Whether touches work the widget, and so are not triggers.
    private var isControl: Bool {
        switch widget.type {
        case "button", "menu", "textfield", "numberfield", "slider", "switch", "checkbox", "stepper", "picker",
             "datepicker", "colourpicker", "map", "video", "webview":
            return true
        case "image": return widget.has("on_tap")
        case "row": return widget.has("on_tap")
        case "list": return widget.has("on_select") || widget.has("on_delete")
        default: return false
        }
    }

    @ViewBuilder
    private var content: some View {
        switch widget.type {
        case "vstack":
            VStack(alignment: horizontalAlignment(widget.string("align")), spacing: spacing) {
                children
            }
            .environment(\.luaInStack, true)
        case "hstack":
            HStack(alignment: verticalAlignment(widget.string("align")), spacing: spacing) {
                children
            }
            .environment(\.luaInStack, true)
        case "scroll":
            if widget.boolean("horizontal") == true {
                ScrollView(.horizontal) {
                    HStack(spacing: spacing) { children }
                }
            } else {
                ScrollView {
                    VStack(alignment: horizontalAlignment(widget.string("align")), spacing: spacing) {
                        children
                    }
                    .frame(maxWidth: .infinity,
                           alignment: Alignment(horizontal: horizontalAlignment(widget.string("align")), vertical: .top))
                }
            }
        case "card":
            VStack(alignment: horizontalAlignment(widget.string("align")), spacing: spacing ?? 8) {
                children
            }
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: horizontalAlignment(widget.string("align")),
                                                             vertical: .center))
            .padding(16)
            .background(colour(widget.string("background")) ?? Self.cardColour,
                        in: RoundedRectangle(cornerRadius: widget.number("corner_radius").map { CGFloat($0) } ?? 14))
            .environment(\.luaInStack, true)
        case "empty":
            ContentUnavailableView {
                if let icon = widget.string("icon") {
                    Label(widget.string("title") ?? "", systemImage: icon)
                } else {
                    Text(widget.string("title") ?? "")
                }
            } description: {
                if let message = widget.string("message") { Text(message) }
            } actions: {
                children
            }
        case "toolbar", "tabs", "screen":
            EmptyView()  // drawn by the screen or the interface
        case "grid":
            GridWidget(widget: widget, session: session)
        case "form":
            Form { children }
                .environment(\.luaInForm, true)
        case "section":
            Section {
                children
            } header: {
                if let title = widget.string("title") { Text(title) }
            } footer: {
                if let footer = widget.string("footer") { Text(footer) }
            }
        case "label":
            LabelWidget(widget: widget)
        case "button":
            ButtonWidget(widget: widget, session: session)
        case "menu":
            MenuWidget(widget: widget, session: session)
        case "row":
            RowWidget(widget: widget, session: session)
        case "textfield":
            TextFieldWidget(widget: widget, session: session)
        case "numberfield":
            NumberFieldWidget(widget: widget, session: session)
        case "slider":
            SliderWidget(widget: widget, session: session)
        case "switch":
            ToggleWidget(widget: widget, session: session, isCheckbox: false)
        case "checkbox":
            ToggleWidget(widget: widget, session: session, isCheckbox: true)
        case "stepper":
            StepperWidget(widget: widget, session: session)
        case "picker":
            PickerWidget(widget: widget, session: session)
        case "datepicker":
            DatePickerWidget(widget: widget, session: session)
        case "colourpicker":
            ColourPickerWidget(widget: widget, session: session)
        case "list":
            ListWidget(widget: widget, session: session)
        case "image":
            ImageWidget(widget: widget, fileDirectory: session.fileDirectory, session: session)
        case "camera":
            CameraWidget(widget: widget, session: session)
        case "chart":
            ChartWidget(widget: widget)
        case "qrcode":
            QRCodeWidget(widget: widget)
        case "canvas":
            CanvasWidget(widget: widget, session: session)
        case "map":
            MapWidget(widget: widget, session: session)
        case "video":
            VideoWidget(widget: widget, session: session)
        case "webview":
            WebWidget(widget: widget, session: session)
        case "progress":
            if let value = widget.number("value") {
                ProgressView(value: min(max(value, 0), 1)) {
                    if let title = widget.string("title") { Text(title) }
                }
            } else {
                ProgressView {
                    if let title = widget.string("title") { Text(title) }
                }
            }
        case "spacer":
            Spacer(minLength: 0)
        case "divider":
            Divider()
        default:
            Text("Unknown widget \(widget.type)")
                .foregroundStyle(.red)
        }
    }

    private static var cardColour: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    private var spacing: CGFloat? {
        widget.number("spacing").map { CGFloat($0) }
    }

    private var children: some View {
        ForEach(widget.children) { child in
            WidgetView(widget: child, session: session)
        }
    }
}

// MARK: - Common properties

struct CommonModifiers: ViewModifier {
    let widget: LuaWidget

    func body(content: Content) -> some View {
        content
            .disabled(widget.boolean("enabled") == false)
            .padding(widget.number("padding").map { CGFloat($0) } ?? 0)
            .frame(width: widget.number("width").map { CGFloat($0) },
                   height: widget.number("height").map { CGFloat($0) })
            .frame(maxWidth: widget.boolean("grow") == true ? .infinity : nil,
                   alignment: Alignment(horizontal: horizontalAlignment(widget.string("align")), vertical: .center))
            // A row's colour is its icon's.
            .modifier(Foreground(name: widget.type == "row" ? nil : widget.string("colour")))
            .modifier(Background(widget: widget))
    }
}

/// A widget's `background` and `corner_radius`. Cards draw their own.
private struct Background: ViewModifier {
    let widget: LuaWidget

    func body(content: Content) -> some View {
        let fill = colour(widget.string("background")) ?? .clear
        if widget.type == "card" {
            content
        } else if let radius = widget.number("corner_radius") {
            content
                .background(fill)
                .clipShape(RoundedRectangle(cornerRadius: CGFloat(max(radius, 0))))
        } else {
            content.background(fill)
        }
    }
}

/// Colours the controls inside, when `name` is a colour.
struct Tint: ViewModifier {
    let name: String?

    func body(content: Content) -> some View {
        if let colour = colour(name) {
            content.tint(colour).environment(\.luaTint, colour)
        } else {
            content
        }
    }
}

/// A colour for text and symbols, only when the script chose one, so that
/// controls keep their own colours otherwise.
private struct Foreground: ViewModifier {
    let name: String?
    @Environment(\.luaTint) private var tint

    func body(content: Content) -> some View {
        if let colour = name == "accent" ? tint ?? .accentColor : colour(name) {
            content.foregroundStyle(colour).tint(colour)
        } else {
            content
        }
    }
}

func horizontalAlignment(_ name: String?) -> HorizontalAlignment {
    switch name {
    case "center": return .center
    case "trailing": return .trailing
    default: return .leading
    }
}

func verticalAlignment(_ name: String?) -> VerticalAlignment {
    switch name {
    case "top": return .top
    case "bottom": return .bottom
    default: return .center
    }
}

/// A named colour (`"red"`) or a hex colour (`"#F80"`, `"#FF8800"`,
/// `"#FF8800CC"`).
func colour(_ name: String?) -> Color? {
    guard let name else { return nil }
    switch name {
    case "red": return .red
    case "orange": return .orange
    case "yellow": return .yellow
    case "green": return .green
    case "mint": return .mint
    case "teal": return .teal
    case "cyan": return .cyan
    case "blue": return .blue
    case "indigo": return .indigo
    case "purple": return .purple
    case "pink": return .pink
    case "brown": return .brown
    case "white": return .white
    case "gray", "grey": return .gray
    case "black": return .black
    case "clear": return .clear
    case "primary": return .primary
    case "secondary": return .secondary
    case "accent": return .accentColor
    default: break
    }
    guard name.hasPrefix("#") else { return nil }
    var hex = String(name.dropFirst())
    if hex.count == 3 || hex.count == 4 {
        hex = hex.map { "\($0)\($0)" }.joined()
    }
    guard hex.count == 6 || hex.count == 8, let value = UInt64(hex, radix: 16) else { return nil }
    let hasAlpha = hex.count == 8
    let r = Double((value >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
    let g = Double((value >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
    let b = Double((value >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
    let a = hasAlpha ? Double(value & 0xFF) / 255 : 1
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
}

// MARK: - Text

struct LabelWidget: View {
    let widget: LuaWidget

    var body: some View {
        var text = Text(widget.string("text") ?? "")
            .font(font)
        if widget.boolean("bold") == true { text = text.bold() }
        if widget.boolean("italic") == true { text = text.italic() }
        if widget.boolean("monospaced") == true { text = text.monospaced() }
        return text
            .lineLimit(widget.number("lines").map { max(1, Int($0)) })
            .multilineTextAlignment(textAlignment)
            .frame(maxWidth: widget.string("align") == nil ? nil : .infinity,
                   alignment: Alignment(horizontal: horizontalAlignment(widget.string("align")), vertical: .center))
    }

    private var font: Font {
        switch widget.string("style") {
        case "large_title": return .largeTitle
        case "title": return .title
        case "title2": return .title2
        case "title3": return .title3
        case "headline": return .headline
        case "subheadline": return .subheadline
        case "callout": return .callout
        case "footnote": return .footnote
        case "caption": return .caption
        default: return .body
        }
    }

    private var textAlignment: TextAlignment {
        switch widget.string("align") {
        case "center": return .center
        case "trailing": return .trailing
        default: return .leading
        }
    }
}

// MARK: - Controls

private struct ButtonWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    private var controlSize: ControlSize {
        switch widget.string("size") {
        case "small": return .small
        case "large": return .large
        default: return .regular
        }
    }

    @Environment(\.luaInForm) private var inForm
    @Environment(\.luaInStack) private var inStack

    var body: some View {
        let style = widget.string("style")
        let button = Button(role: style == "destructive" ? .destructive : nil) {
            session.send(.tap(widget.id))
        } label: {
            ButtonLabel(widget: widget)
                .frame(maxWidth: widget.boolean("grow") == true ? .infinity : nil)
        }
        .controlSize(controlSize)
        switch style {
        case "bordered", "destructive": button.buttonStyle(.bordered)
        case "prominent": button.buttonStyle(.borderedProminent)
        case "plain": button.buttonStyle(.borderless)
        default:
            // A form row with several plain buttons would tap them all.
            if inForm && inStack {
                button.buttonStyle(.borderless)
            } else {
                button
            }
        }
    }
}

/// A button's title, icon or both.
struct ButtonLabel: View {
    let widget: LuaWidget

    var body: some View {
        if let icon = widget.string("icon") {
            if let title = widget.string("title") {
                Label(title, systemImage: icon)
            } else {
                Image(systemName: icon)
            }
        } else {
            Text(widget.string("title") ?? "")
        }
    }
}

/// A button that opens a menu.
private struct MenuWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        Menu {
            ForEach(widget.children) { MenuItem(widget: $0, session: session) }
        } label: {
            if widget.string("title") == nil, widget.string("icon") == nil {
                Label("More", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            } else {
                ButtonLabel(widget: widget)
            }
        }
    }
}

/// A line of a menu. Menus lay out their own contents, so the properties
/// for size and colour do not apply.
private struct MenuItem: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        if widget.boolean("hidden") != true {
            content
                .disabled(widget.boolean("enabled") == false)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch widget.type {
        case "button":
            Button(role: widget.string("style") == "destructive" ? .destructive : nil) {
                session.send(.tap(widget.id))
            } label: {
                ButtonLabel(widget: widget)
            }
            // The script's tint would colour the icon but not the title.
            .modifier(Tint(name: widget.string("style") == "destructive" ? "red" : nil))
        case "switch", "checkbox":
            ToggleWidget(widget: widget, session: session, isCheckbox: false)
        case "picker":
            PickerWidget(widget: widget, session: session)
        case "divider":
            Divider()
        case "section":
            Section(widget.string("title") ?? "") {
                ForEach(widget.children) { MenuItem(widget: $0, session: session) }
            }
        case "menu":
            MenuWidget(widget: widget, session: session)
        default:
            EmptyView()
        }
    }
}

/// A line of a form, as in Settings: an icon, a title, a detail at the
/// right and a chevron.
private struct RowWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        let item = LuaWidgetItem(title: widget.string("title") ?? "", subtitle: widget.string("subtitle"),
                                 detail: widget.string("detail"), icon: widget.string("icon"),
                                 colour: widget.string("colour"))
        RowView(item: item, chevron: widget.boolean("chevron") ?? widget.has("on_tap"),
                onTap: widget.has("on_tap") ? { session.send(.tap(widget.id)) } : nil)
    }
}

/// A row of a list or form.
struct RowView: View {
    let item: LuaWidgetItem
    let chevron: Bool
    let onTap: (() -> Void)?
    @Environment(\.luaTint) private var tint

    var body: some View {
        if let onTap {
            Button(action: onTap) {
                content.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var iconColour: Color {
        (item.colour == "accent" ? nil : colour(item.colour)) ?? tint ?? .accentColor
    }

    private var content: some View {
        HStack(spacing: 12) {
            if let icon = item.icon {
                Image(systemName: icon)
                    .foregroundStyle(iconColour)
                    .frame(width: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .foregroundStyle(.primary)
                if let subtitle = item.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let detail = item.detail {
                Text(detail)
                    .foregroundStyle(.secondary)
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct TextFieldWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var text: String
    @Environment(\.luaInForm) private var inForm

    init(widget: LuaWidget, session: LuaInterfaceSession) {
        self.widget = widget
        self.session = session
        _text = State(initialValue: widget.string("value") ?? "")
    }

    var body: some View {
        let title = widget.string("title")
        let placeholder = widget.string("placeholder") ?? title ?? ""
        LabeledField(title: title) {
            Group {
                if widget.boolean("secure") == true {
                    SecureField(placeholder, text: $text)
                } else if let lines = widget.number("lines"), lines > 1 {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(Int(min(lines, 100))...)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .modifier(FieldStyle(inForm: inForm))
            .onSubmit { session.send(.submit(widget.id, .string(text))) }
            .modifier(DoneButton(isNeeded: (widget.number("lines") ?? 1) > 1
                                 || ["number", "decimal", "phone"].contains(widget.string("keyboard"))))
            #if os(iOS)
            .keyboardType(keyboardType)
            .textInputAutocapitalization(autocapitalization)
            .autocorrectionDisabled(widget.string("keyboard").map { $0 != "default" } ?? false)
            #endif
        }
        .onChange(of: text) { _, text in
            if text != (widget.string("value") ?? "") {
                session.send(.change(widget.id, .string(text)))
            }
        }
        .onChange(of: widget.revision) { _, _ in
            text = widget.string("value") ?? ""
        }
    }

    #if os(iOS)
    private var keyboardType: UIKeyboardType {
        switch widget.string("keyboard") {
        case "email": return .emailAddress
        case "url": return .URL
        case "number": return .numberPad
        case "decimal": return .decimalPad
        case "phone": return .phonePad
        default: return .default
        }
    }

    private var autocapitalization: TextInputAutocapitalization {
        widget.string("keyboard").map { $0 == "default" ? .sentences : .never } ?? .sentences
    }
    #endif
}

/// A Done button over keyboards that have no key to put them away.
private struct DoneButton: ViewModifier {
    let isNeeded: Bool
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .focused($isFocused)
            .toolbar {
                if isNeeded, isFocused {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { isFocused = false }
                    }
                }
            }
        #else
        content
        #endif
    }
}

/// Fields have borders, except in forms, whose rows are their borders.
private struct FieldStyle: ViewModifier {
    let inForm: Bool

    func body(content: Content) -> some View {
        if inForm {
            content
        } else {
            content.textFieldStyle(.roundedBorder)
        }
    }
}

private struct InFormKey: EnvironmentKey {
    static let defaultValue = false
}

private struct InStackKey: EnvironmentKey {
    static let defaultValue = false
}

private struct TintKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    var luaInForm: Bool {
        get { self[InFormKey.self] }
        set { self[InFormKey.self] = newValue }
    }

    /// The script's `tint`, if it chose one: what "accent" means.
    var luaTint: Color? {
        get { self[TintKey.self] }
        set { self[TintKey.self] = newValue }
    }

    var luaInStack: Bool {
        get { self[InStackKey.self] }
        set { self[InStackKey.self] = newValue }
    }
}

/// A field with its title beside it, as in Settings, when it has one.
private struct LabeledField<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

    var body: some View {
        if let title {
            LabeledContent(title) { content }
        } else {
            content
        }
    }
}

private struct NumberFieldWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var text: String
    @Environment(\.luaInForm) private var inForm

    init(widget: LuaWidget, session: LuaInterfaceSession) {
        self.widget = widget
        self.session = session
        _text = State(initialValue: Self.format(widget.number("value"), integer: widget.boolean("integer") == true))
    }

    var body: some View {
        LabeledField(title: widget.string("title")) {
            TextField(widget.string("placeholder") ?? "", text: $text)
                .modifier(FieldStyle(inForm: inForm))
                .multilineTextAlignment(widget.string("title") == nil ? .leading : .trailing)
                #if os(iOS)
                .keyboardType(widget.boolean("integer") == true && (widget.number("min") ?? -1) >= 0
                              ? .numberPad : .decimalPad)
                #endif
                .onSubmit { session.send(.submit(widget.id, value)) }
                .modifier(DoneButton(isNeeded: true))
        }
        .onChange(of: text) { _, _ in
            session.send(.change(widget.id, value))
        }
        .onChange(of: widget.revision) { _, _ in
            text = Self.format(widget.number("value"), integer: widget.boolean("integer") == true)
        }
    }

    /// The number typed, kept within min and max, or null.
    private var value: LuaWidgetValue {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard var number = Double(cleaned), number.isFinite else { return .null }
        if widget.boolean("integer") == true { number = number.rounded(.towardZero) }
        if let min = widget.number("min") { number = Swift.max(number, min) }
        if let max = widget.number("max") { number = Swift.min(number, max) }
        return .number(number)
    }

    static func format(_ number: Double?, integer: Bool) -> String {
        guard let number else { return "" }
        if number.rounded() == number, abs(number) < 1e15 { return String(Int(number)) }
        return String(number)
    }
}

private struct SliderWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var value: Double

    init(widget: LuaWidget, session: LuaInterfaceSession) {
        self.widget = widget
        self.session = session
        _value = State(initialValue: widget.number("value") ?? 0)
    }

    var body: some View {
        let low = widget.number("min") ?? 0
        let high = Swift.max(widget.number("max") ?? 1, low)
        VStack(alignment: .leading, spacing: 4) {
            if let title = widget.string("title") {
                Text(title)
            }
            if let step = widget.number("step"), step > 0, high > low {
                Slider(value: $value, in: low...high, step: step)
            } else {
                Slider(value: $value, in: low...(high > low ? high : low + 1))
            }
        }
        .onChange(of: value) { _, value in
            if value != widget.number("value") {
                session.send(.change(widget.id, .number(value)))
            }
        }
        .onChange(of: widget.revision) { _, _ in
            value = widget.number("value") ?? 0
        }
    }
}

private struct ToggleWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    let isCheckbox: Bool
    @Environment(\.luaTint) private var tint

    var body: some View {
        let isOn = Binding {
            widget.boolean("value") ?? false
        } set: { value in
            session.send(.change(widget.id, .boolean(value)))
        }
        if isCheckbox {
            Button {
                isOn.wrappedValue.toggle()
            } label: {
                Label {
                    Text(widget.string("title") ?? "")
                        .foregroundStyle(.primary)
                } icon: {
                    Image(systemName: isOn.wrappedValue ? "checkmark.square.fill" : "square")
                        .foregroundStyle(tint ?? .accentColor)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
        } else {
            Toggle(widget.string("title") ?? "", isOn: isOn)
        }
    }
}

private struct StepperWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        let low = widget.number("min") ?? -Double.greatestFiniteMagnitude
        let high = Swift.max(widget.number("max") ?? Double.greatestFiniteMagnitude, low)
        let step = widget.number("step").flatMap { $0 > 0 ? $0 : nil } ?? 1
        let current = widget.number("value") ?? 0
        Stepper(widget.string("title") ?? "") {
            send(Swift.min(current + step, high))
        } onDecrement: {
            send(Swift.max(current - step, low))
        }
    }

    private func send(_ value: Double) {
        if value != widget.number("value") {
            session.send(.change(widget.id, .number(value)))
        }
    }
}

private struct PickerWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        let items = widget.items
        let selection = Binding {
            Int(widget.number("value") ?? 1)
        } set: { index in
            session.send(.change(widget.id, .number(Double(index))))
        }
        let picker = Picker(widget.string("title") ?? "", selection: selection) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if let icon = item.icon {
                    Label(item.title, systemImage: icon).tag(index + 1)
                } else {
                    Text(item.title).tag(index + 1)
                }
            }
        }
        switch widget.string("style") {
        case "segmented": picker.pickerStyle(.segmented)
        #if os(iOS)
        case "wheel": picker.pickerStyle(.wheel)
        #endif
        case "inline": picker.pickerStyle(.inline)
        default: picker.pickerStyle(.menu)
        }
    }
}

private struct DatePickerWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var date: Date

    init(widget: LuaWidget, session: LuaInterfaceSession) {
        self.widget = widget
        self.session = session
        _date = State(initialValue: Self.date(widget))
    }

    var body: some View {
        let low = widget.number("min").map { Date(timeIntervalSince1970: $0) } ?? .distantPast
        let high = Swift.max(widget.number("max").map { Date(timeIntervalSince1970: $0) } ?? .distantFuture, low)
        let picker = DatePicker(widget.string("title") ?? "", selection: $date, in: low...high,
                                displayedComponents: components)
        Group {
            switch widget.string("style") {
            case "graphical": picker.datePickerStyle(.graphical)
            #if os(iOS)
            case "wheel": picker.datePickerStyle(.wheel)
            #endif
            default: picker.datePickerStyle(.compact)
            }
        }
        .onChange(of: date) { _, date in
            // Whole seconds, as os.time has.
            let time = date.timeIntervalSince1970.rounded(.down)
            if time != widget.number("value")?.rounded(.down) {
                session.send(.change(widget.id, .number(time)))
            }
        }
        .onChange(of: widget.revision) { _, _ in
            date = Self.date(widget)
        }
    }

    private var components: DatePickerComponents {
        switch widget.string("mode") {
        case "time": return .hourAndMinute
        case "datetime": return [.date, .hourAndMinute]
        default: return .date
        }
    }

    private static func date(_ widget: LuaWidget) -> Date {
        widget.number("value").map { Date(timeIntervalSince1970: $0) } ?? Date()
    }
}

private struct ListWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    /// An item with its place in `items`, from 1, and an identity that
    /// stays with it when others come and go, so that they move smoothly.
    private struct Row: Identifiable {
        struct ID: Hashable {
            var title: String
            var occurrence: Int
        }
        var id: ID
        var index: Int
        var item: LuaWidgetItem
    }

    /// Neighbouring rows with the same `section`.
    private struct Group: Identifiable {
        var id: Int
        var title: String?
        var rows: [Row]
    }

    private var groups: [Group] {
        var groups: [Group] = []
        var seen: [String: Int] = [:]
        for (offset, item) in widget.items.enumerated() {
            let occurrence = seen[item.title, default: 0]
            seen[item.title] = occurrence + 1
            let row = Row(id: Row.ID(title: item.title, occurrence: occurrence), index: offset + 1, item: item)
            if let last = groups.last, last.title == item.section {
                groups[groups.count - 1].rows.append(row)
            } else {
                groups.append(Group(id: groups.count, title: item.section, rows: [row]))
            }
        }
        return groups
    }

    var body: some View {
        let list = List {
            ForEach(groups) { group in
                Section {
                    rows(group.rows)
                } header: {
                    if let title = group.title { Text(title) }
                }
            }
        }
        .animation(.default, value: widget.items)
        if widget.string("style") == "plain" {
            list.listStyle(.plain)
        } else {
            list
        }
    }

    private func rows(_ rows: [Row]) -> some View {
        ForEach(rows) { row in
            RowView(item: row.item, chevron: widget.has("on_select") && widget.boolean("chevron") != false,
                    onTap: widget.has("on_select") ? {
                        session.send(.select(widget.id, index: row.index))
                    } : nil)
        }
        .onDelete(perform: widget.has("on_delete") ? { offsets in
            for offset in offsets.sorted(by: >) {
                session.send(.delete(widget.id, index: rows[offset].index))
            }
        } : nil)
    }
}

/// The camera's live picture, or why there is none.
private struct CameraWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var isOn = false
    @State private var failure: String?

    var body: some View {
        sized
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(failure ?? "Camera")
            .accessibilityIdentifier("cameraPreview")
            .task { await show() }
    }

    /// As tall as an upright photo, unless the script gives a height.
    @ViewBuilder
    private var sized: some View {
        if widget.number("height") == nil {
            picture.aspectRatio(3 / 4, contentMode: .fit)
        } else {
            picture
        }
    }

    private var picture: some View {
        ZStack {
            Color.black
            if isOn, let preview = session.cameraPreview {
                preview(widget.string("fit") == "fill")
            } else if let failure {
                Text(failure)
                    .font(.callout)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
        .clipped()
        .pictureTouches(widget, session) { place, size in
            let fills = widget.string("fit") == "fill"
            guard let convert = session.cameraPicturePoint else { return pointInFilledView(place, size) }
            return convert(place, size, fills)
        }
    }

    /// Keeps the camera on until the widget goes, which cancels the task.
    private func show() async {
        guard let sensing = session.sensing, session.cameraPreview != nil else {
            failure = "the camera is not available here"
            return
        }
        do {
            let id = try await sensing.openCameraPreview()
            isOn = true
            while !Task.isCancelled { try? await Task.sleep(nanoseconds: 3_600_000_000_000) }
            isOn = false
            sensing.closeCameraPreview(id)
        } catch {
            failure = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

struct ImageWidget: View {
    let widget: LuaWidget
    /// The folder that image files are in.
    let fileDirectory: URL?
    /// Takes touches; `nil` on the Home Screen.
    var session: LuaInterfaceSession?

    var body: some View {
        if let session, widget.has("on_tap") {
            Button {
                session.send(.tap(widget.id))
            } label: {
                picture.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Picture")
        } else {
            picture
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let symbol = widget.string("symbol") {
            Image(systemName: symbol)
                .resizable()
                .aspectRatio(contentMode: widget.string("fit") == "fill" ? .fill : .fit)
                .frame(maxWidth: widget.number("width") == nil ? 44 : nil,
                       maxHeight: widget.number("height") == nil ? 44 : nil)
                .pictureTouches(widget, session, picturePoint: pointInFilledView)
        } else if let (image, imageSize) = loadImage() {
            if widget.string("fit") == "fill", widget.number("height") != nil {
                // Cut to the height given, and to the width there is.
                Color.clear
                    .overlay {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
                    .pictureTouches(widget, session) { place, size in
                        Self.pointInCutPicture(place, size, imageSize)
                    }
            } else {
                image
                    .resizable()
                    .aspectRatio(contentMode: widget.string("fit") == "fill" ? .fill : .fit)
                    .clipped()
                    .pictureTouches(widget, session, picturePoint: pointInFilledView)
            }
        } else {
            Image(systemName: "photo")
                .foregroundStyle(.secondary)
        }
    }

    /// The place in a picture that covers a view, with its edges cut off.
    static func pointInCutPicture(_ place: CGPoint, _ size: CGSize, _ imageSize: CGSize) -> LuaPicturePoint? {
        guard CGRect(origin: .zero, size: size).contains(place), imageSize.width > 0, imageSize.height > 0 else {
            return nil
        }
        let scale = max(size.width / imageSize.width, size.height / imageSize.height)
        let width = imageSize.width * scale, height = imageSize.height * scale
        return LuaPicturePoint(x: (place.x + (width - size.width) / 2) / width,
                               y: (place.y + (height - size.height) / 2) / height)
    }

    /// The image given as data, or in a file inside the folder, and its size.
    private func loadImage() -> (Image, CGSize)? {
        if let text = widget.string("data") {
            guard let data = Data(base64Encoded: text) else { return nil }
            #if canImport(UIKit)
            return UIImage(data: data).map { (Image(uiImage: $0), $0.size) }
            #elseif canImport(AppKit)
            return NSImage(data: data).map { (Image(nsImage: $0), $0.size) }
            #else
            return nil
            #endif
        }
        guard let path = localFile(widget.string("file"), in: fileDirectory)?.path else { return nil }
        #if canImport(UIKit)
        return UIImage(contentsOfFile: path).map { (Image(uiImage: $0), $0.size) }
        #elseif canImport(AppKit)
        return NSImage(contentsOfFile: path).map { (Image(nsImage: $0), $0.size) }
        #else
        return nil
        #endif
    }
}
#endif
