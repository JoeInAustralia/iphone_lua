import Foundation

/// A finger on the canvas or on a picture, for `on_touch`.
public struct LuaTouch: Sendable, Equatable {
    public typealias Phase = LuaInterfaceEvent.TouchPhase

    /// Stays the same from `began` to `ended` and is not used again.
    public var id: Int
    public var phase: Phase
    /// In points from the top left of what is touched.
    public var x: Double
    public var y: Double
    /// 2 for the second tap of a double tap, and so on.
    public var taps: Int
    /// Seconds, on the clock that the triggers' times are on.
    public var time: Double
    /// The rough size of the area that the finger covers, in points.
    public var radius: Double

    public init(id: Int, phase: Phase, x: Double, y: Double, taps: Int = 1, time: Double = 0, radius: Double = 0) {
        self.id = id
        self.phase = phase
        self.x = x
        self.y = y
        self.taps = taps
        self.time = time
        self.radius = radius
    }

    var fields: [String: LuaWidgetValue] {
        ["phase": .string(phase.rawValue), "x": .number(x), "y": .number(y), "taps": .number(Double(taps)),
         "time": .number((time * 10_000).rounded() / 10_000), "radius": .number(radius)]
    }
}

extension LuaInterfaceEvent {
    /// A picture was touched: calls `on_touch`. `pictureX` and `pictureY`
    /// are fractions of the picture from its top left, `nil` beside it.
    public static func touch(_ touch: LuaTouch, on widgetID: Int, pictureX: Double? = nil,
                             pictureY: Double? = nil) -> Self {
        var fields = touch.fields
        fields["event"] = .string("touch")
        fields["id"] = .number(Double(widgetID))
        fields["touch"] = .number(Double(touch.id))
        if let pictureX, let pictureY {
            fields["picture_x"] = .number((pictureX * 10_000).rounded() / 10_000)
            fields["picture_y"] = .number((pictureY * 10_000).rounded() / 10_000)
        }
        return Self(fields)
    }
}

/// A gesture that can set off a trigger.
public enum LuaTouchTrigger: String, Sendable, CaseIterable {
    case tap
    case doubleTap = "double_tap"
    case longPress = "long_press"
}

/// A gesture made with a number of fingers.
public struct LuaTouchGesture: Sendable, Hashable {
    public var trigger: LuaTouchTrigger
    public var fingers: Int

    public init(_ trigger: LuaTouchTrigger, fingers: Int = 1) {
        self.trigger = trigger
        self.fingers = fingers
    }
}

/// Finds taps, double taps and long presses among touches. Give it every
/// touch, and call `advance` when the `deadline` comes.
public struct TouchDetector: Sendable {
    /// How long until a tap is a long press, if long presses are wanted.
    static let pressTime = 0.5
    /// How soon the second tap of a double tap must start.
    static let doubleTime = 0.3
    /// How far a finger may slip, in points.
    static let slip = 12.0
    /// How far apart the taps of a double tap may be.
    static let doubleDistance = 45.0

    /// The gestures to look for. A tap waits for a possible second one only
    /// if double taps are among them.
    public private(set) var wanted: Set<LuaTouchGesture>

    private struct Point {
        var x: Double, y: Double
        func distance(to other: Point) -> Double {
            ((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
        }
    }

    /// Where the fingers that are down came down.
    private var down: [Int: Point] = [:]
    /// From the first finger down to the last one up.
    private var most = 0
    private var place = Point(x: 0, y: 0)
    private var lastDown = 0.0
    private var isSpoilt = false
    private var isSecond = false

    /// A tap that may become a double tap.
    private struct Tap {
        var fingers: Int
        var place: Point
        var deadline: Double
    }
    private var first: Tap?

    public init(_ wanted: Set<LuaTouchGesture> = []) { self.wanted = wanted }

    /// When to call `advance`, if no other touch comes first.
    public var deadline: Double? {
        if down.isEmpty { return first?.deadline }
        guard !isSpoilt, wants(.longPress, down.count), down.count == most else { return nil }
        return lastDown + Self.pressTime
    }

    private func wants(_ trigger: LuaTouchTrigger, _ fingers: Int) -> Bool {
        wanted.contains(LuaTouchGesture(trigger, fingers: fingers))
    }

    /// The tap that waited is only a tap.
    private mutating func settleFirst() -> [LuaTouchGesture] {
        guard let tap = first else { return [] }
        first = nil
        return wants(.tap, tap.fingers) ? [LuaTouchGesture(.tap, fingers: tap.fingers)] : []
    }

    public mutating func advance(to time: Double) -> [LuaTouchGesture] {
        guard let deadline, time >= deadline else { return [] }
        if down.isEmpty { return settleFirst() }
        isSpoilt = true
        return settleFirst() + [LuaTouchGesture(.longPress, fingers: down.count)]
    }

    /// `x` and `y` are on the screen. Returns the gestures now complete.
    public mutating func process(_ id: Int, _ phase: LuaTouch.Phase, x: Double, y: Double,
                                 time: Double) -> [LuaTouchGesture] {
        // A timer may be late.
        var found = advance(to: time)
        let point = Point(x: x, y: y)
        switch phase {
        case .began:
            if down.isEmpty {
                most = 0
                place = point
                isSpoilt = false
                isSecond = first.map { $0.place.distance(to: point) <= Self.doubleDistance } ?? false
                if !isSecond { found += settleFirst() }
            }
            down[id] = point
            most = max(most, down.count)
            lastDown = time
        case .moved:
            if let start = down[id], start.distance(to: point) > Self.slip { isSpoilt = true }
        case .cancelled:
            guard down.removeValue(forKey: id) != nil else { break }
            isSpoilt = true
            if down.isEmpty { found += settleFirst() }
        case .ended:
            guard let start = down.removeValue(forKey: id) else { break }
            if start.distance(to: point) > Self.slip || time - lastDown >= Self.pressTime && wants(.longPress, most) {
                isSpoilt = true
            }
            guard down.isEmpty else { break }
            if isSpoilt {
                found += settleFirst()
            } else if isSecond, first?.fingers == most {
                first = nil
                found.append(LuaTouchGesture(.doubleTap, fingers: most))
            } else {
                found += settleFirst()
                first = Tap(fingers: most, place: place, deadline: time + Self.doubleTime)
                if !wants(.doubleTap, most) { found += settleFirst() }
            }
        }
        return found
    }
}
