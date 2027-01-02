import Foundation

// Recognizes, in what the camera sees, the triggers of the `camera` library,
// and measures the light.

/// A part of the picture, in fractions of it from the top left.
struct LuaCameraArea: Hashable {
    var x = 0.0
    var y = 0.0
    var width = 1.0
    var height = 1.0

    static let all = LuaCameraArea()

    func contains(_ x: Double, _ y: Double) -> Bool {
        x >= self.x && x <= self.x + width && y >= self.y && y <= self.y + height
    }

    /// The cells of a grid of `count` that this part covers along one side;
    /// at least one.
    static func cells(_ start: Double, _ length: Double, of count: Int) -> Range<Int> {
        let first = min(max(Int((start * Double(count)).rounded(.down)), 0), count - 1)
        let end = min(Int(((start + length) * Double(count)).rounded(.up)), count)
        return first..<max(end, first + 1)
    }
}

extension LuaCameraArea {
    /// From a script's request; everything when it names no area.
    init(_ request: Any?) {
        let fields = request as? [String: Any] ?? [:]
        func number(_ name: String, _ other: Double) -> Double { HostBridge.number(fields[name]) ?? other }
        self.init(x: number("x", 0), y: number("y", 0), width: number("width", 1), height: number("height", 1))
    }
}

/// Finds movement, by comparing the picture with what it was in the last
/// seconds. The camera itself has to be still.
struct MovementDetector {
    struct Movement: Equatable {
        /// How much of the area changed, from 0 to 1.
        var amount: Double
        /// The middle of what changed.
        var x: Double
        var y: Double
    }

    /// How much brighter or darker a cell must be, of 255.
    private let threshold: Float
    /// How much of the area must change.
    private let share: Double
    private let area: LuaCameraArea
    /// Movement counts as new after this long without.
    private let gap: TimeInterval

    /// How long a change takes to become part of the background.
    private static let memory = 1.5
    /// The first moments only show what the background is.
    private static let learning = 1.0
    /// A change of the light or the camera's exposure affects all cells
    /// alike, and counts only beyond this.
    private static let lightChange: Float = 25

    private var background: [Float] = []
    private var width = 0
    private var readyTime = 0.0
    private var lastTime = 0.0
    private var streak = 0
    private var lastMovement: TimeInterval?
    private var skipping: TimeInterval?

    /// `sensitivity` is from 0 (only large, clear movements) to 1.
    init(sensitivity: Double, area: LuaCameraArea = .all, gap: TimeInterval = 2) {
        threshold = Float(30 - 24 * sensitivity)
        share = 0.2 * pow(0.01, sensitivity)
        self.area = area
        self.gap = gap
    }

    /// Learns the background anew: the camera shows something else.
    mutating func restart() {
        background = []
        streak = 0
    }

    /// Ignores the next seconds.
    mutating func skip(_ seconds: TimeInterval) { skipping = seconds }

    /// Returns a movement when it starts.
    mutating func process(_ frame: LuaCameraFrame) -> Movement? {
        guard background.count == frame.brightness.count, width == frame.width else {
            background = frame.brightness.map(Float.init)
            width = frame.width
            readyTime = frame.time + Self.learning
            lastTime = frame.time
            streak = 0
            return nil
        }
        if let skipping {
            self.skipping = nil
            readyTime = max(readyTime, frame.time + skipping)
        }
        let rate = Float(1 - exp(-min(max(frame.time - lastTime, 0), 1) / Self.memory))
        lastTime = frame.time

        // The typical change of the whole picture is the light's.
        var changes = [Float](repeating: 0, count: background.count)
        for i in changes.indices { changes[i] = Float(frame.brightness[i]) - background[i] }
        let light = min(max(Self.median(changes), -Self.lightChange), Self.lightChange)

        var count = 0, sumX = 0, sumY = 0
        let columns = LuaCameraArea.cells(area.x, area.width, of: frame.width)
        let rows = LuaCameraArea.cells(area.y, area.height, of: frame.height)
        for y in rows {
            for x in columns where abs(changes[y * frame.width + x] - light) > threshold {
                count += 1
                sumX += x
                sumY += y
            }
        }
        for i in background.indices { background[i] += rate * changes[i] }

        guard frame.time >= readyTime else { return nil }
        let amount = Double(count) / Double(columns.count * rows.count)
        guard count > 0, amount >= share else {
            streak = 0
            return nil
        }
        // One odd frame is not a movement.
        streak += 1
        guard streak >= 2 else { return nil }
        let isNew = lastMovement.map { frame.time - $0 >= gap } ?? true
        lastMovement = frame.time
        guard isNew else { return nil }
        return Movement(amount: amount,
                        x: (Double(sumX) / Double(count) + 0.5) / Double(frame.width),
                        y: (Double(sumY) / Double(count) + 0.5) / Double(frame.height))
    }

    private static func median(_ values: [Float]) -> Float {
        // Whole numbers are exact enough, and quick to count.
        var counts = [Int](repeating: 0, count: 511)
        for value in values { counts[min(max(Int(value.rounded()) + 255, 0), 510)] += 1 }
        var seen = 0
        for (i, count) in counts.enumerated() {
            seen += count
            if seen * 2 >= values.count { return Float(i - 255) }
        }
        return 0
    }
}

/// Remembers the barcodes already reported, so that one that stays in view
/// is reported once.
struct BarcodeTracker {
    static let standardGap = 2.0

    private struct Code: Hashable {
        var kind: String
        var text: String
    }

    /// A code counts as new after this long out of view.
    var gap: TimeInterval
    private var lastSeen: [Code: TimeInterval] = [:]
    /// Counts only the time the camera was on.
    private var clock = 0.0
    private var lastTime: TimeInterval?

    init(gap: TimeInterval) { self.gap = gap }

    /// Notes which of the reported codes are still in view.
    mutating func update(_ frame: LuaCameraFrame) {
        clock += min(max(frame.time - (lastTime ?? frame.time), 0), 0.5)
        lastTime = frame.time
        for code in frame.barcodes {
            let key = Code(kind: code.kind, text: code.text)
            if let last = lastSeen[key], clock - last < gap { lastSeen[key] = clock }
        }
        // Forget the others only when gone for as long as a gap may be, so
        // that a longer one asked for later still holds.
        lastSeen = lastSeen.filter { clock - $0.value < 3600 }
    }

    /// Whether the code is to be reported, which this counts as done.
    mutating func take(_ code: LuaBarcode) -> Bool {
        let key = Code(kind: code.kind, text: code.text)
        if let last = lastSeen[key], clock - last < gap { return false }
        lastSeen[key] = clock
        return true
    }
}

/// Measures how much light there is, as a light meter does: from how bright
/// the picture is and how the camera is set to get it.
struct BrightnessMeter {
    private let area: LuaCameraArea
    /// Seconds of frames for each reading.
    private let interval: TimeInterval

    private var sum = 0.0
    private var count = 0
    private var start: TimeInterval?

    init(area: LuaCameraArea = .all, interval: TimeInterval) {
        self.area = area
        self.interval = interval
    }

    /// Returns a reading, in lux, when there are enough frames for one.
    mutating func process(_ frame: LuaCameraFrame) -> Double? {
        guard let lux = Self.lux(of: frame, in: area) else { return nil }
        let start = start ?? frame.time
        self.start = start
        sum += lux
        count += 1
        // Frames come at times that vary a little.
        guard frame.time - start >= interval - 0.02 else { return nil }
        let mean = sum / Double(count)
        sum = 0
        count = 0
        self.start = frame.time
        return Self.rounded(mean)
    }

    /// `nil` when the camera is not ready.
    static func lux(of frame: LuaCameraFrame, in area: LuaCameraArea) -> Double? {
        guard frame.isSettled, let middle = frame.exposure?.middleGray else { return nil }
        let columns = LuaCameraArea.cells(area.x, area.width, of: frame.width)
        let rows = LuaCameraArea.cells(area.y, area.height, of: frame.height)
        var sum = 0.0
        for y in rows {
            for x in columns { sum += light[Int(frame.brightness[y * frame.width + x])] }
        }
        // Medium gray reflects 18 percent of the light.
        return middle * sum / Double(columns.count * rows.count) / 0.18
    }

    /// How much light the values in a picture stand for, from 0 to 1. They
    /// are not in proportion to it, but follow the sRGB curve.
    private static let light: [Double] = (0...255).map { value in
        let value = Double(value) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    /// Three digits are more than the camera is good for.
    static func rounded(_ lux: Double) -> Double {
        guard lux.isFinite, lux >= 0.001 else { return 0 }
        let digits = 2 - Int(log10(lux).rounded(.down))
        let scale = pow(10, Double(abs(digits)))
        return digits >= 0 ? (lux * scale).rounded() / scale : (lux / scale).rounded() * scale
    }
}

/// Notices when it gets bright or dark.
struct LightDetector {
    enum Change { case bright, dark }

    private let change: Change
    private let level: Double
    private let area: LuaCameraArea
    /// How far the light must go back before the change counts again, so that
    /// light around the level does not set it off time after time.
    private static let margin = 1.25
    /// How long it must last: a shadow passing by does not count.
    private static let duration = 0.3

    private var since: TimeInterval?
    private var isReported = false

    init(_ change: Change, level: Double, area: LuaCameraArea = .all) {
        self.change = change
        self.level = level
        self.area = area
    }

    /// Returns how bright it is, in lux, when it has become so.
    mutating func process(_ frame: LuaCameraFrame) -> Double? {
        guard let lux = BrightnessMeter.lux(of: frame, in: area) else { return nil }
        if isReported {
            let isBack = change == .bright ? lux < level / Self.margin : lux > level * Self.margin
            if isBack { isReported = false }
        }
        guard change == .bright ? lux >= level : lux <= level else {
            since = nil
            return nil
        }
        let start = since ?? frame.time
        since = start
        guard !isReported, frame.time - start >= Self.duration - 0.02 else { return nil }
        isReported = true
        return BrightnessMeter.rounded(lux)
    }
}
