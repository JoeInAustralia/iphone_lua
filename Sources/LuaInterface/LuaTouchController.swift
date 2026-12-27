#if canImport(SwiftUI)
import Foundation
import LuaRuntime
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
import UIKit.UIGestureRecognizerSubclass
#elseif canImport(AppKit)
import AppKit
#endif

/// Touches on a script's screens: finds the gestures that are triggers, and
/// tells the canvas and pictures which touches were part of one. Part of a
/// `LuaInterfaceSession`.
///
/// A touch reaches `on_touch` at once, as drawing and dragging need. When it
/// turns out to complete a double tap or a long press that is a trigger,
/// `on_touch` gets `cancelled` in place of `ended`.
///
/// Only watches: buttons, scrolling and the app's Close button work as ever,
/// and touches on them are never triggers.
@MainActor
@Observable
final class LuaTouchController {
    /// Whether some gesture is a trigger.
    private(set) var isWatching = false

    @ObservationIgnored private let sensing: LuaSensing?
    @ObservationIgnored private var detector = TouchDetector()
    @ObservationIgnored private var timer: Task<Void, Never>?

    init(sensing: LuaSensing?) {
        self.sensing = sensing
        sensing?.onTouchGesturesChange = { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.gesturesChanged() }
            }
        }
    }

    private func gesturesChanged() {
        let wanted = sensing?.touchGestures ?? []
        guard wanted != detector.wanted else { return }
        detector = TouchDetector(wanted)
        timer?.cancel()
        isWatching = !wanted.isEmpty
        #if canImport(UIKit)
        followed.removeAll()
        #endif
    }

    /// Seconds on the clock of the triggers, from a touch's own time.
    func time(_ timestamp: TimeInterval) -> Double { timestamp - (sensing?.started ?? 0) }

    private func found(_ gestures: [LuaTouchGesture]) {
        for gesture in gestures {
            #if canImport(UIKit)
            if gesture.trigger != .tap { claimed.formUnion(followed.keys) }
            #endif
            sensing?.touched(gesture)
        }
        timer?.cancel()
        guard let deadline = detector.deadline else { return }
        timer = Task { [weak self] in
            let wait = max(deadline - ProcessInfo.processInfo.systemUptime, 0)
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            // Never before the deadline, or nothing would happen.
            found(detector.advance(to: max(deadline, ProcessInfo.processInfo.systemUptime)))
        }
    }

    #if canImport(UIKit)
    private struct Report: Equatable {
        var phase: LuaTouch.Phase
        var time: TimeInterval
    }

    /// The touches of the gesture going on, with what was last heard of
    /// each. Both the window and the thing touched tell, in any order.
    @ObservationIgnored private var followed: [ObjectIdentifier: (number: Int, last: Report)] = [:]
    @ObservationIgnored private var claimed: Set<ObjectIdentifier> = []
    @ObservationIgnored private var lastNumber = 0
    @ObservationIgnored private let regions = NSHashTable<UIView>.weakObjects()

    func add(_ region: UIView) { regions.add(region) }

    /// Takes note of a touch, unless that has been done.
    func note(_ touch: UITouch, _ phase: LuaTouch.Phase) {
        guard isWatching else { return }
        let key = ObjectIdentifier(touch)
        let report = Report(phase: phase, time: touch.timestamp)
        if followed[key]?.last == report { return }
        if phase == .began {
            // UIKit uses its objects again, as for the second tap of two.
            if !followed.values.contains(where: { [.began, .moved].contains($0.last.phase) }) { followed.removeAll() }
            claimed.remove(key)
            guard counts(touch) else { return }
            lastNumber += 1
            followed[key] = (lastNumber, report)
        } else {
            guard followed[key] != nil else { return }
            followed[key]?.last = report
        }
        guard let number = followed[key]?.number else { return }
        let place = touch.location(in: nil)
        found(detector.process(number, phase, x: place.x, y: place.y, time: touch.timestamp))
    }

    /// Whether the touch has been part of a double tap or long press that
    /// is a trigger.
    func isClaimed(_ touch: UITouch) -> Bool { claimed.contains(ObjectIdentifier(touch)) }

    /// Whether a touch is on the script's contents and not on a control.
    private func counts(_ touch: UITouch) -> Bool {
        guard let window = touch.window, let touched = touch.view.flatMap(Self.presentation(of:)) else { return false }
        let place = touch.location(in: window)
        // What a sheet or dialog covers does not count.
        let candidates = regions.allObjects.compactMap { $0 as? any TouchRegion }.filter {
            $0.window === window && Self.presentation(of: $0) === touched
        }
        // The canvas covers the screens.
        let hasCanvas = candidates.contains { $0.region == .canvas }
        let hit = candidates.filter { region in
            guard !hasCanvas || region.region == .canvas || region.region == .canvasControl else { return false }
            let area = region.area
            return area.convert(area.bounds, to: window).contains(place)
        }
        return hit.contains { !$0.region.isControl } && !hit.contains { $0.region.isControl }
    }

    /// The view directly in the window that holds this one: each sheet and
    /// dialog has its own.
    private static func presentation(of view: UIView) -> UIView? {
        var view = view
        while let parent = view.superview, !(parent is UIWindow) { view = parent }
        return view.superview == nil ? nil : view
    }
    #endif
}

// MARK: - Regions

/// What a part of the screen is, for touches.
enum TouchRegionKind {
    case content, control, canvas, canvasControl

    var isControl: Bool { self == .control || self == .canvasControl }
}

extension View {
    /// Says what touches on this view are, while gestures are triggers.
    func touchRegion(_ kind: TouchRegionKind, _ session: LuaTouchController) -> some View {
        background {
            #if canImport(UIKit)
            if session.isWatching {
                RegionMarker(kind: kind, touches: session)
                    .accessibilityHidden(true)
            }
            #endif
        }
    }

    /// Watches all touches on the window, while gestures are triggers.
    func watchingTouches(_ touches: LuaTouchController) -> some View {
        background {
            #if canImport(UIKit)
            if touches.isWatching {
                Watcher(touches: touches)
                    .accessibilityHidden(true)
            }
            #endif
        }
    }
}

#if canImport(UIKit)
@MainActor
protocol TouchRegion: UIView {
    var region: TouchRegionKind { get }
    /// The view whose bounds are the region.
    var area: UIView { get }
}

private struct RegionMarker: UIViewRepresentable {
    let kind: TouchRegionKind
    let touches: LuaTouchController

    func makeUIView(context: Context) -> MarkerView {
        let view = MarkerView(region: kind)
        touches.add(view)
        return view
    }

    func updateUIView(_ view: MarkerView, context: Context) {}
}

/// Not seen, and lets touches through.
private final class MarkerView: UIView, TouchRegion {
    let region: TouchRegionKind

    init(region: TouchRegionKind) {
        self.region = region
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// In a form the whole row of a control works it.
    var area: UIView {
        guard region.isControl else { return self }
        var view: UIView? = superview
        while let current = view {
            if current is UICollectionViewCell || current is UITableViewCell { return current }
            view = current.superview
        }
        return self
    }
}

/// Adds a `TouchWatcher` to the window it is in.
private struct Watcher: UIViewRepresentable {
    let touches: LuaTouchController

    func makeUIView(context: Context) -> WatcherView { WatcherView(touches: touches) }
    func updateUIView(_ view: WatcherView, context: Context) {}
    static func dismantleUIView(_ view: WatcherView, coordinator: ()) { view.leave() }
}

private final class WatcherView: UIView {
    private let watcher: TouchWatcher

    init(touches: LuaTouchController) {
        watcher = TouchWatcher(touches: touches)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        leave()
        window?.addGestureRecognizer(watcher)
    }

    func leave() { watcher.view?.removeGestureRecognizer(watcher) }
}

/// Sees every touch and never recognises anything, so that it is in nobody's
/// way.
private final class TouchWatcher: UIGestureRecognizer {
    private let touches: LuaTouchController

    init(touches: LuaTouchController) {
        self.touches = touches
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    private func note(_ set: Set<UITouch>, _ phase: LuaTouch.Phase, _ event: UIEvent) {
        for touch in set { touches.note(touch, phase) }
        // Failing makes it ready for the next touches.
        let isOver = (event.allTouches ?? set).allSatisfy { $0.phase == .ended || $0.phase == .cancelled }
        if isOver { state = .failed }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { note(touches, .began, event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { note(touches, .moved, event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { note(touches, .ended, event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { note(touches, .cancelled, event) }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}

/// Numbers the touches on a view and describes them for scripts.
@MainActor
final class TouchReporter {
    private weak var view: UIView?
    private let touches: LuaTouchController
    private let send: (LuaTouch) -> Void
    private var known: [ObjectIdentifier: LuaTouch] = [:]
    private var lastNumber = 0

    init(view: UIView, touches: LuaTouchController, send: @escaping (LuaTouch) -> Void) {
        self.view = view
        self.touches = touches
        self.send = send
    }

    var isEmpty: Bool { known.isEmpty }

    func report(_ set: Set<UITouch>, _ phase: LuaTouch.Phase) {
        // In a steady order when several start together.
        for touch in set.sorted(by: { $0.timestamp < $1.timestamp }) {
            touches.note(touch, phase)
            let key = ObjectIdentifier(touch)
            if phase == .began { lastNumber += 1 }
            guard let number = phase == .began ? lastNumber : known[key]?.id else { continue }
            let place = touch.location(in: view)
            let new = LuaTouch(id: number, phase: phase != .began && touches.isClaimed(touch) ? .cancelled : phase,
                               x: place.x, y: place.y, taps: max(touch.tapCount, 1),
                               time: touches.time(touch.timestamp), radius: touch.majorRadius)
            known[key] = new.phase == .began || new.phase == .moved ? new : nil
            send(new)
        }
    }

    /// Nothing more will be heard of the touches.
    func cancel() {
        for var touch in known.values.sorted(by: { $0.id < $1.id }) {
            touch.phase = .cancelled
            send(touch)
        }
        known.removeAll()
    }
}
#endif

// MARK: - Pictures

extension View {
    /// Sends touches on a picture to the widget's `on_touch`, if it has one.
    /// - Parameter picturePoint: Turns a place on the view of this size into
    ///   one in the picture, or `nil` beside it.
    @ViewBuilder
    func pictureTouches(_ widget: LuaWidget, _ session: LuaInterfaceSession?,
                        picturePoint: @escaping @MainActor (CGPoint, CGSize) -> LuaPicturePoint?) -> some View {
        if let session, widget.has("on_touch"), widget.boolean("enabled") != false {
            overlay {
                PictureTouches(touches: session.touches) { touch, size in
                    let point = picturePoint(CGPoint(x: touch.x, y: touch.y), size)
                    session.send(.touch(touch, on: widget.id, pictureX: point?.x, pictureY: point?.y))
                }
            }
        } else {
            self
        }
    }
}

/// The place in a picture that fills a view.
func pointInFilledView(_ place: CGPoint, _ size: CGSize) -> LuaPicturePoint? {
    guard CGRect(origin: .zero, size: size).contains(place) else { return nil }
    return LuaPicturePoint(x: place.x / size.width, y: place.y / size.height)
}

#if canImport(UIKit)
private struct PictureTouches: UIViewRepresentable {
    let touches: LuaTouchController
    let send: @MainActor (LuaTouch, CGSize) -> Void

    func makeUIView(context: Context) -> PictureTouchView { PictureTouchView(touches: touches, send: send) }
    func updateUIView(_ view: PictureTouchView, context: Context) { view.send = send }
    static func dismantleUIView(_ view: PictureTouchView, coordinator: ()) { view.recognizer.reporter?.cancel() }
}

private final class PictureTouchView: UIView {
    var send: @MainActor (LuaTouch, CGSize) -> Void
    let recognizer = PictureTouchRecognizer(target: nil, action: nil)

    init(touches: LuaTouchController, send: @escaping @MainActor (LuaTouch, CGSize) -> Void) {
        self.send = send
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        // With VoiceOver, touches still go to the script, as on the canvas.
        isAccessibilityElement = true
        accessibilityLabel = "Picture"
        accessibilityIdentifier = "touchPicture"
        accessibilityTraits = [.image, .allowsDirectInteraction]
        recognizer.reporter = TouchReporter(view: self, touches: touches) { [weak self] touch in
            guard let self else { return }
            self.send(touch, bounds.size)
        }
        addGestureRecognizer(recognizer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }
}

/// Takes the touches on a picture from the first moment, so that dragging on
/// it does not scroll the screen.
private final class PictureTouchRecognizer: UIGestureRecognizer {
    var reporter: TouchReporter?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        reporter?.report(touches, .began)
        state = state == .possible ? .began : .changed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        reporter?.report(touches, .moved)
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        reporter?.report(touches, .ended)
        finish(event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        reporter?.report(touches, .cancelled)
        finish(event)
    }

    /// A touch that a trigger claimed is not in the reporter any more, so
    /// this asks UIKit for the fingers still down.
    private func finish(_ event: UIEvent) {
        let left = event.touches(for: self) ?? []
        let isOver = left.allSatisfy { $0.phase == .ended || $0.phase == .cancelled }
        state = isOver ? .ended : .changed
    }

    override func reset() {
        super.reset()
        reporter?.cancel()
    }

    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}

#elseif canImport(AppKit)
private struct PictureTouches: NSViewRepresentable {
    let touches: LuaTouchController
    let send: @MainActor (LuaTouch, CGSize) -> Void

    func makeNSView(context: Context) -> PictureMouseView { PictureMouseView(touches: touches, send: send) }
    func updateNSView(_ view: PictureMouseView, context: Context) { view.send = send }
}

/// Reports the mouse as a touch.
private final class PictureMouseView: NSView {
    private let touches: LuaTouchController
    var send: @MainActor (LuaTouch, CGSize) -> Void
    private var number = 0

    init(touches: LuaTouchController, send: @escaping @MainActor (LuaTouch, CGSize) -> Void) {
        self.touches = touches
        self.send = send
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    private func report(_ event: NSEvent, _ phase: LuaTouch.Phase) {
        let place = convert(event.locationInWindow, from: nil)
        send(LuaTouch(id: number, phase: phase, x: place.x, y: bounds.height - place.y,
                      taps: max(event.clickCount, 1), time: touches.time(event.timestamp)), bounds.size)
    }

    override func mouseDown(with event: NSEvent) {
        number += 1
        report(event, .began)
    }
    override func mouseDragged(with event: NSEvent) { report(event, .moved) }
    override func mouseUp(with event: NSEvent) { report(event, .ended) }
}
#endif
#endif
