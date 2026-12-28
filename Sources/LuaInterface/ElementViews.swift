#if canImport(SwiftUI)
import Charts
import CoreImage
import CoreImage.CIFilterBuiltins
import LuaRuntime
import SwiftUI

// MARK: - Sizes

private struct FillsScreenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the widget is alone on its screen, and so fills it.
    var luaFillsScreen: Bool {
        get { self[FillsScreenKey.self] }
        set { self[FillsScreenKey.self] = newValue }
    }
}

/// The height of a widget that has none of its own, unless the script gives
/// one or the widget fills the screen.
struct DefaultHeight: ViewModifier {
    let widget: LuaWidget
    let height: CGFloat
    @Environment(\.luaFillsScreen) private var fillsScreen

    func body(content: Content) -> some View {
        content.frame(height: widget.number("height") == nil && !fillsScreen ? height : nil)
    }
}

// MARK: - Colours

struct ColourPickerWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var chosen: Color
    @Environment(\.self) private var environment

    init(widget: LuaWidget, session: LuaInterfaceSession) {
        self.widget = widget
        self.session = session
        _chosen = State(initialValue: colour(widget.string("value")) ?? .black)
    }

    var body: some View {
        Group {
            if let title = widget.string("title") {
                ColorPicker(title, selection: $chosen, supportsOpacity: widget.boolean("opacity") == true)
            } else {
                ColorPicker("Colour", selection: $chosen, supportsOpacity: widget.boolean("opacity") == true)
                    .labelsHidden()
            }
        }
        .onChange(of: chosen) { _, chosen in
            let text = Self.hex(chosen.resolve(in: environment))
            // The script's own colour is not news to it.
            let known = colour(widget.string("value")).map { Self.hex($0.resolve(in: environment)) }
            if text != known { session.send(.change(widget.id, .string(text))) }
        }
        .onChange(of: widget.revision) { _, _ in
            chosen = colour(widget.string("value")) ?? .black
        }
    }

    /// `#RRGGBB`, or `#RRGGBBAA` for a colour that is not opaque.
    static func hex(_ colour: Color.Resolved) -> String {
        func byte(_ value: Float) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        let text = String(format: "#%02X%02X%02X", byte(colour.red), byte(colour.green), byte(colour.blue))
        let alpha = byte(colour.opacity)
        return alpha == 255 ? text : text + String(format: "%02X", alpha)
    }
}

// MARK: - Grids

struct GridWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession

    var body: some View {
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(widget.children) { child in
                WidgetView(widget: child, session: session)
            }
        }
        .environment(\.luaInStack, true)
    }

    private var spacing: CGFloat { CGFloat(widget.number("spacing") ?? 8) }

    /// As many columns as the script asks for, or as fit.
    private var columns: [GridItem] {
        let align = widget.string("align").map { Alignment(horizontal: horizontalAlignment($0), vertical: .center) }
        if let count = widget.number("columns") {
            return Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: align ?? .center),
                         count: max(1, Int(count)))
        }
        return [GridItem(.adaptive(minimum: CGFloat(max(widget.number("min_width") ?? 100, 1))), spacing: spacing,
                         alignment: align ?? .center)]
    }
}

// MARK: - Charts

struct ChartWidget: View {
    let widget: LuaWidget

    /// One number of one series.
    struct Mark: Identifiable {
        var id: Int
        var series: String
        var style: String
        /// Across: a number (for dates, seconds since 1970) and a name.
        var x: Double
        var name: String
        var y: Double
    }

    enum Across { case numbers, dates, names }

    /// What to draw, worked out from the script's series.
    struct Plot {
        var marks: [Mark] = []
        /// The names of the series, each different.
        var series: [String] = []
        var colours: [Color] = []
        var across = Across.numbers
        var hasBars = false
        var hasLegend = false
        /// For dates: the time that a bar covers.
        var barUnit = Calendar.Component.day

        static let palette: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .brown, .indigo]

        init(_ widget: LuaWidget, tint: Color? = nil) {
            let given = widget.chartSeries
            let hasNames = given.contains { series in
                series.points.contains { if case .name = $0.x { return true } else { return false } }
            }
            hasBars = given.contains { $0.style == "bar" }
            // Bars stand side by side, however far apart their numbers are.
            across = hasNames ? .names : widget.boolean("dates") == true ? .dates : hasBars ? .names : .numbers
            hasLegend = given.count > 1 && given.contains { $0.title != nil }
            for (index, one) in given.enumerated() {
                let title = one.title ?? "Series \(index + 1)"
                var name = title
                var count = 1
                while series.contains(name) {
                    count += 1
                    name = "\(title) \(count)"
                }
                series.append(name)
                colours.append(colour(one.colour) ?? (index == 0 ? tint : nil) ?? Self.palette[index % Self.palette.count])
                for (position, point) in one.points.enumerated() {
                    var mark = Mark(id: marks.count, series: name, style: one.style, x: Double(position + 1),
                                    name: "\(position + 1)", y: point.y)
                    switch point.x {
                    case .number(let x)?:
                        mark.x = x
                        mark.name = x.formatted(.number.grouping(.never))
                    case .name(let text)?:
                        mark.name = text
                    case nil:
                        break
                    }
                    marks.append(mark)
                }
            }
            if across == .dates { barUnit = Self.unit(for: marks.map(\.x)) }
        }

        /// The longest unit that keeps these times apart.
        static func unit(for times: [Double]) -> Calendar.Component {
            let sorted = Set(times).sorted()
            let gap = zip(sorted, sorted.dropFirst()).map { $1 - $0 }.min() ?? 86_400
            switch gap {
            case (360 * 86_400)...: return .year
            case (28 * 86_400)...: return .month
            // A day is an hour shorter when summer time starts.
            case (23 * 3600)...: return .day
            case 3600...: return .hour
            default: return .minute
            }
        }

        /// The names to write under the chart: all, or some when there are
        /// too many to read.
        var axisNames: [String]? {
            guard across == .names else { return nil }
            var seen = Set<String>()
            let names = marks.map(\.name).filter { seen.insert($0).inserted }
            guard names.count > 12 else { return nil }
            let step = Int((Double(names.count) / 6).rounded(.up))
            return stride(from: 0, to: names.count, by: step).map { names[$0] }
        }
    }

    @Environment(\.luaTint) private var tint

    var body: some View {
        let plot = Plot(widget, tint: tint)
        Chart {
            ForEach(plot.marks) { mark in
                switch plot.across {
                case .names: draw(mark, .value(xName, mark.name))
                case .numbers: draw(mark, .value(xName, mark.x))
                case .dates:
                    let date = Date(timeIntervalSince1970: mark.x)
                    if mark.style == "bar" {
                        draw(mark, .value(xName, date, unit: plot.barUnit))
                    } else {
                        draw(mark, .value(xName, date))
                    }
                }
            }
        }
        .chartForegroundStyleScale(domain: plot.series, range: plot.colours)
        .chartLegend(plot.hasLegend ? .automatic : .hidden)
        .modifier(YScale(low: widget.number("min"), high: widget.number("max"), values: plot.marks.map(\.y),
                         hasBars: plot.hasBars))
        .modifier(XScale(isNumbers: plot.across == .numbers, names: plot.axisNames))
        .modifier(AxisTitles(x: widget.string("x_title"), y: widget.string("y_title")))
        .modifier(DefaultHeight(widget: widget, height: 220))
        .accessibilityIdentifier("chart")
    }

    private var xName: String { widget.string("x_title") ?? "Across" }
    private var yName: String { widget.string("y_title") ?? "Value" }

    @ChartContentBuilder
    private func draw<X: Plottable>(_ mark: Mark, _ x: PlottableValue<X>) -> some ChartContent {
        switch mark.style {
        case "bar":
            BarMark(x: x, y: .value(yName, mark.y))
                .foregroundStyle(by: .value("Series", mark.series))
                .position(by: .value("Series", mark.series))
        case "scatter":
            PointMark(x: x, y: .value(yName, mark.y))
                .foregroundStyle(by: .value("Series", mark.series))
        default:
            LineMark(x: x, y: .value(yName, mark.y), series: .value("Series", mark.series))
                .foregroundStyle(by: .value("Series", mark.series))
        }
    }

    private struct YScale: ViewModifier {
        let low: Double?
        let high: Double?
        let values: [Double]
        let hasBars: Bool

        func body(content: Content) -> some View {
            if low != nil || high != nil {
                let bottom = low ?? min(values.min() ?? 0, hasBars ? 0 : .infinity, high ?? 0)
                let top = high ?? max(values.max() ?? 1, bottom)
                content.chartYScale(domain: bottom...(top > bottom ? top : bottom + 1))
            } else {
                content.chartYScale(domain: .automatic(includesZero: hasBars))
            }
        }
    }

    private struct XScale: ViewModifier {
        let isNumbers: Bool
        let names: [String]?

        func body(content: Content) -> some View {
            if isNumbers {
                content.chartXScale(domain: .automatic(includesZero: false))
            } else if let names {
                content.chartXAxis { AxisMarks(values: names) }
            } else {
                content
            }
        }
    }

    private struct AxisTitles: ViewModifier {
        let x: String?
        let y: String?

        func body(content: Content) -> some View {
            if let x, let y {
                content.chartXAxisLabel(x).chartYAxisLabel(y)
            } else if let x {
                content.chartXAxisLabel(x)
            } else if let y {
                content.chartYAxisLabel(y)
            } else {
                content
            }
        }
    }
}

// MARK: - QR codes

struct QRCodeWidget: View {
    let widget: LuaWidget
    @Environment(\.self) private var environment

    var body: some View {
        let text = widget.string("text") ?? ""
        // Dark on light whatever the appearance, since many readers need it.
        let dark = (colour(widget.string("colour")) ?? .black).resolve(in: environment).cgColor
        let light = (colour(widget.string("background")) ?? .white).resolve(in: environment).cgColor
        if text.isEmpty {
            Color.clear.frame(width: 0, height: 0)
        } else if let image = Self.image(of: text, correction: widget.string("correction"), dark: dark, light: light) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: widget.number("width") == nil && widget.number("height") == nil ? 240 : nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("QR code")
                .accessibilityValue(text)
                .accessibilityIdentifier("qrCode")
        } else {
            Text("Too much text for a QR code")
                .foregroundStyle(.secondary)
        }
    }

    private static let context = CIContext()

    /// One pixel for each square, with the empty border that readers need;
    /// `nil` when the text is too long.
    static func image(of text: String, correction: String?, dark: CGColor, light: CGColor) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        switch correction {
        case "low": filter.correctionLevel = "L"
        case "quartile": filter.correctionLevel = "Q"
        case "high": filter.correctionLevel = "H"
        default: filter.correctionLevel = "M"
        }
        guard let code = filter.outputImage, !code.extent.isEmpty else { return nil }
        // The generator's own border is one square wide.
        let area = code.extent.insetBy(dx: -3, dy: -3)
        let colours = CIFilter.falseColor()
        colours.inputImage = code.composited(over: CIImage(color: .white)).cropped(to: area)
        colours.color0 = CIColor(cgColor: dark)
        colours.color1 = CIColor(cgColor: light)
        guard let output = colours.outputImage else { return nil }
        return context.createCGImage(output, from: area)
    }
}

// MARK: - Canvases

/// What a `canvas` widget shows.
@MainActor
@Observable
final class LuaWidgetPicture {
    var image: CGImage?
}

/// A picture that the script draws with the `graphics` library, at the size
/// the widget has.
struct CanvasWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @Environment(\.displayScale) private var scale

    var body: some View {
        let picture = session.picture(of: widget.id)
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Color.clear
                if let image = picture.image {
                    // Until there is one for a new size, the old picture is
                    // not stretched.
                    Image(decorative: image, scale: scale)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            .onAppear { report(proxy.size) }
            .onChange(of: proxy.size) { _, size in report(size) }
        }
        .modifier(DefaultHeight(widget: widget, height: 200))
        .pictureTouches(widget, session, picturePoint: pointInFilledView)
        .accessibilityIdentifier("canvasWidget")
        .task(id: widget.number("frame_rate")) {
            guard let rate = widget.number("frame_rate"), rate > 0 else { return }
            while !Task.isCancelled {
                session.send(.canvasWidgetFrame(widget.id, time: ProcessInfo.processInfo.systemUptime))
                try? await Task.sleep(nanoseconds: UInt64(1_000_000_000 / rate))
            }
        }
    }

    private func report(_ size: CGSize) {
        guard size.width >= 1, size.height >= 1 else { return }
        session.canvasWidgetSized(widget.id, LuaCanvasSize(width: size.width, height: size.height, scale: scale))
    }
}
#endif
