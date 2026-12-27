#if canImport(SwiftUI)
import LuaRuntime
import SwiftUI

/// The canvas with its title bar, or over the whole screen with a small
/// close button.
struct CanvasScreen: View {
    let options: LuaCanvasOptions
    let canvas: LuaCanvasController
    let touches: LuaTouchController
    let onClose: (() -> Void)?

    var body: some View {
        if options.isFullScreen {
            CanvasView(canvas: canvas, touches: touches, options: options)
                .ignoresSafeArea()
                .background(background.ignoresSafeArea())
                .overlay(alignment: .topLeading) { closeButton }
                #if os(iOS)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                #endif
        } else {
            NavigationStack {
                CanvasView(canvas: canvas, touches: touches, options: options)
                    .ignoresSafeArea(.keyboard)
                    .background(background.ignoresSafeArea())
                    .navigationTitle(options.title)
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(.visible, for: .navigationBar)
                    #endif
                    .toolbar {
                        if let onClose {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close", action: onClose)
                                    .accessibilityIdentifier("closeCanvas")
                            }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var closeButton: some View {
        if let onClose {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.footnote.bold())
                    .foregroundStyle(.primary)
                    .frame(width: 32, height: 32)
                    .background(.ultraThinMaterial, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(8)
            .touchRegion(.canvasControl, touches)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("closeCanvas")
        }
    }

    private var background: Color {
        let colour = options.background
        return Color(.sRGB, red: Double(colour.red) / 255, green: Double(colour.green) / 255,
                     blue: Double(colour.blue) / 255, opacity: Double(colour.alpha) / 255)
    }
}

#if canImport(UIKit)
import UIKit

private struct CanvasView: UIViewRepresentable {
    let canvas: LuaCanvasController
    let touches: LuaTouchController
    let options: LuaCanvasOptions

    func makeUIView(context: Context) -> CanvasUIView { CanvasUIView(canvas: canvas, touches: touches) }

    func updateUIView(_ view: CanvasUIView, context: Context) {
        view.setFrameRate(options.isAnimated ? options.frameRate : nil)
        view.accessibilityLabel = options.title.isEmpty ? "Canvas" : options.title
        view.setNeedsLayout()
    }

    static func dismantleUIView(_ view: CanvasUIView, coordinator: ()) {
        view.setFrameRate(nil)
    }
}

/// Shows the pictures and reports touches, keys, frames and its size.
final class CanvasUIView: UIView, CanvasDisplaying, TouchRegion {
    let region = TouchRegionKind.canvas
    var area: UIView { self }

    private let canvas: LuaCanvasController
    private var displayLink: CADisplayLink?
    private var reporter: TouchReporter?
    /// The names of the keys held down, so that they are released under the
    /// name they were pressed with.
    private var pressed: [UIKeyboardHIDUsage: String] = [:]

    init(canvas: LuaCanvasController, touches: LuaTouchController) {
        self.canvas = canvas
        super.init(frame: .zero)
        reporter = TouchReporter(view: self, touches: touches) { [weak canvas] in canvas?.touch($0) }
        touches.add(self)
        isMultipleTouchEnabled = true
        isOpaque = false
        // A new size shows the old picture unstretched until the next.
        layer.contentsGravity = .topLeft
        layer.masksToBounds = true
        isAccessibilityElement = true
        accessibilityIdentifier = "canvas"
        accessibilityTraits = [.image, .allowsDirectInteraction]
        canvas.view = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func display(_ frame: LuaCanvasFrame) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = frame.image
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let window else { return }
        let scale = window.screen.scale
        layer.contentsScale = scale
        canvas.laidOut(LuaCanvasSize(width: bounds.width, height: bounds.height, scale: scale))
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            setNeedsLayout()
            becomeFirstResponder()
        }
    }

    // MARK: Frames

    /// `nil` stops the frames.
    func setFrameRate(_ rate: Double?) {
        guard let rate else {
            displayLink?.invalidate()
            displayLink = nil
            return
        }
        if displayLink == nil {
            let link = CADisplayLink(target: FrameTarget(self), selector: #selector(FrameTarget.tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        let wanted = Float(rate)
        displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: min(wanted, 30), maximum: wanted, preferred: wanted)
    }

    /// Display links keep their target alive, which must not be the view.
    private final class FrameTarget: NSObject {
        weak var view: CanvasUIView?
        init(_ view: CanvasUIView) { self.view = view }

        @MainActor @objc func tick(_ link: CADisplayLink) {
            guard let view else {
                link.invalidate()
                return
            }
            view.canvas.frameTick(at: link.targetTimestamp)
        }
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A dialog may have taken the keyboard.
        if !isFirstResponder { becomeFirstResponder() }
        reporter?.report(touches, .began)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        reporter?.report(touches, .moved)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        reporter?.report(touches, .ended)
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        reporter?.report(touches, .cancelled)
    }

    // MARK: Hardware keyboard

    override var canBecomeFirstResponder: Bool { true }

    private func send(_ presses: Set<UIPress>, isDown: Bool) {
        for press in presses {
            guard let key = press.key else { continue }
            let name = isDown ? Self.name(of: key) : pressed[key.keyCode] ?? Self.name(of: key)
            guard !name.isEmpty else { continue }
            pressed[key.keyCode] = isDown ? name : nil
            let flags = key.modifierFlags
            canvas.key(.key(name, isDown: isDown, text: Self.isNamed(key.keyCode) ? "" : key.characters,
                            shift: flags.contains(.shift), control: flags.contains(.control),
                            option: flags.contains(.alternate), command: flags.contains(.command)))
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        send(presses, isDown: true)
        // The system's own shortcuts still work.
        let others = presses.filter { $0.key == nil || $0.key?.modifierFlags.contains(.command) == true }
        if !others.isEmpty { super.pressesBegan(others, with: event) }
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        send(presses, isDown: false)
        super.pressesEnded(presses, with: event)
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        send(presses, isDown: false)
        super.pressesCancelled(presses, with: event)
    }

    private static let names: [UIKeyboardHIDUsage: String] = [
        .keyboardLeftArrow: "left", .keyboardRightArrow: "right", .keyboardUpArrow: "up",
        .keyboardDownArrow: "down", .keyboardReturnOrEnter: "return", .keypadEnter: "return",
        .keyboardEscape: "escape", .keyboardTab: "tab", .keyboardDeleteOrBackspace: "delete",
        .keyboardLeftShift: "shift", .keyboardRightShift: "shift", .keyboardLeftControl: "control",
        .keyboardRightControl: "control", .keyboardLeftAlt: "option", .keyboardRightAlt: "option",
        .keyboardLeftGUI: "command", .keyboardRightGUI: "command", .keyboardCapsLock: "capslock",
    ]

    private static func isNamed(_ code: UIKeyboardHIDUsage) -> Bool { names[code] != nil }

    private static func name(of key: UIKey) -> String {
        if key.keyCode == .keyboardSpacebar { return "space" }
        return names[key.keyCode] ?? key.charactersIgnoringModifiers.lowercased()
    }
}

#elseif canImport(AppKit)
import AppKit

private struct CanvasView: NSViewRepresentable {
    let canvas: LuaCanvasController
    let touches: LuaTouchController
    let options: LuaCanvasOptions

    func makeNSView(context: Context) -> CanvasNSView { CanvasNSView(canvas: canvas, touches: touches) }

    func updateNSView(_ view: CanvasNSView, context: Context) {
        view.setFrameRate(options.isAnimated ? options.frameRate : nil)
        view.needsLayout = true
    }

    static func dismantleNSView(_ view: CanvasNSView, coordinator: ()) {
        view.setFrameRate(nil)
    }
}

/// Shows the pictures and reports the mouse (as a touch), keys, frames and
/// its size.
final class CanvasNSView: NSView, CanvasDisplaying {
    private let canvas: LuaCanvasController
    private var picture: CGImage?
    private var link: CADisplayLink?
    private let touches: LuaTouchController
    private var touchID = 0

    init(canvas: LuaCanvasController, touches: LuaTouchController) {
        self.canvas = canvas
        self.touches = touches
        super.init(frame: .zero)
        canvas.view = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func display(_ frame: LuaCanvasFrame) {
        picture = frame.image
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let picture, let context = NSGraphicsContext.current?.cgContext else { return }
        let scale = window?.backingScaleFactor ?? 1
        let size = CGSize(width: CGFloat(picture.width) / scale, height: CGFloat(picture.height) / scale)
        context.draw(picture, in: CGRect(origin: CGPoint(x: 0, y: bounds.height - size.height), size: size))
    }

    override func layout() {
        super.layout()
        guard let window else { return }
        canvas.laidOut(LuaCanvasSize(width: bounds.width, height: bounds.height, scale: window.backingScaleFactor))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
        window?.makeFirstResponder(self)
    }

    // MARK: Frames

    func setFrameRate(_ rate: Double?) {
        guard let rate else {
            link?.invalidate()
            link = nil
            return
        }
        if link == nil {
            let new = displayLink(target: self, selector: #selector(tick(_:)))
            new.add(to: .main, forMode: .common)
            link = new
        }
        let wanted = Float(rate)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: min(wanted, 30), maximum: wanted, preferred: wanted)
    }

    @objc private func tick(_ link: CADisplayLink) {
        canvas.frameTick(at: link.targetTimestamp)
    }

    // MARK: Mouse

    private func send(_ event: NSEvent, _ phase: LuaInterfaceEvent.TouchPhase) {
        let point = convert(event.locationInWindow, from: nil)
        canvas.touch(LuaTouch(id: touchID, phase: phase, x: point.x, y: bounds.height - point.y,
                              taps: max(event.clickCount, 1), time: touches.time(event.timestamp)))
    }

    override func mouseDown(with event: NSEvent) {
        touchID += 1
        window?.makeFirstResponder(self)
        send(event, .began)
    }
    override func mouseDragged(with event: NSEvent) { send(event, .moved) }
    override func mouseUp(with event: NSEvent) { send(event, .ended) }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { true }

    private static let names: [UInt16: String] = [
        123: "left", 124: "right", 125: "down", 126: "up", 36: "return", 76: "return", 53: "escape",
        48: "tab", 51: "delete",
    ]

    private func send(_ event: NSEvent, isDown: Bool) {
        let special = Self.names[event.keyCode]
        let plain = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let name = special ?? (plain == " " ? "space" : plain)
        guard !name.isEmpty else { return }
        let flags = event.modifierFlags
        canvas.key(.key(name, isDown: isDown, text: special == nil ? event.characters ?? "" : "",
                        shift: flags.contains(.shift), control: flags.contains(.control),
                        option: flags.contains(.option), command: flags.contains(.command)))
    }

    override func keyDown(with event: NSEvent) {
        if !event.isARepeat { send(event, isDown: true) }
    }
    override func keyUp(with event: NSEvent) { send(event, isDown: false) }
}
#endif
#endif
