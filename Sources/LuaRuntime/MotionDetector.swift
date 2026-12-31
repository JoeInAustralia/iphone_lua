import Foundation

/// Three numbers along the phone's axes: x to the right of the screen, y to
/// its top, z out of it towards the person.
public struct LuaVector: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var length: Double { (x * x + y * y + z * z).squareRoot() }

    static func + (a: LuaVector, b: LuaVector) -> LuaVector { LuaVector(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: LuaVector, b: LuaVector) -> LuaVector { LuaVector(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: LuaVector, k: Double) -> LuaVector { LuaVector(a.x * k, a.y * k, a.z * k) }

    /// The angle between two directions, in degrees.
    func angle(to other: LuaVector) -> Double {
        let lengths = length * other.length
        guard lengths > 0 else { return 0 }
        let cosine = (x * other.x + y * other.y + z * other.z) / lengths
        return acos(min(1, max(-1, cosine))) * 180 / .pi
    }
}

enum LuaAngle {
    /// The same angle, above -180 and up to 180 degrees.
    static func turn(_ angle: Double) -> Double {
        let angle = angle.remainder(dividingBy: 360)
        return angle <= -180 ? 180 : angle
    }
}

/// What the phone's motion sensors measure at one moment.
public struct LuaMotionSample: Sendable, Equatable {
    /// Seconds since the phone started (`ProcessInfo.systemUptime`).
    public var time: TimeInterval
    /// The pull of gravity, in m/s²: at rest on its back, z is -9.81.
    public var gravity: LuaVector
    /// How the phone's speed changes, without gravity, in m/s².
    public var acceleration: LuaVector
    /// Degrees per second around each axis.
    public var rotation: LuaVector
    /// How the phone is held, in degrees: positive when its top edge points
    /// up (pitch, -90 to 90), its right edge down (roll), and it has turned
    /// clockwise, seen from above (yaw). `LuaSensing` has the yaw start at 0.
    public var pitch: Double
    public var roll: Double
    public var yaw: Double
    /// The magnetic field around the phone without that of the phone
    /// itself, in microtesla, and how good it is: `low`, `medium` or
    /// `high`. `nil` until the phone has worked it out.
    public var magneticField: LuaVector?
    public var magneticAccuracy: String?
    /// The magnetic field with that of the phone itself.
    public var rawMagneticField: LuaVector?

    public init(time: TimeInterval, gravity: LuaVector, acceleration: LuaVector = LuaVector(0, 0, 0),
                rotation: LuaVector = LuaVector(0, 0, 0), pitch: Double = 0, roll: Double = 0, yaw: Double = 0,
                magneticField: LuaVector? = nil, magneticAccuracy: String? = nil,
                rawMagneticField: LuaVector? = nil) {
        self.time = time
        self.gravity = gravity
        self.acceleration = acceleration
        self.rotation = rotation
        self.pitch = pitch
        self.roll = roll
        self.yaw = yaw
        self.magneticField = magneticField
        self.magneticAccuracy = magneticAccuracy
        self.rawMagneticField = rawMagneticField
    }
}

/// What the phone can feel happening to it.
public enum LuaMotionTrigger: String, Sendable, CaseIterable {
    case moved
    case pickedUp = "picked_up"
    case putDown = "put_down"
    case shaken
    case dropped
    case faceDown = "face_down"
    case faceUp = "face_up"
    case magnet
}

/// Recognizes the triggers in a stream of samples, about 50 a second.
struct MotionDetector {
    /// Samples a second that it needs.
    static let rate = 50.0

    /// Lying on something, or in someone's hand; `nil` until that is clear.
    private var isHeld: Bool?
    private var isResting = false
    private var stillSince: TimeInterval?
    private var restingGravity = LuaVector(0, 0, 0)
    private var movedAt: TimeInterval?
    private var lastDisturbance: TimeInterval = -.infinity
    private var started: TimeInterval?

    private var shakePeaks: [TimeInterval] = []
    private var isShakePeak = false
    private var lastShake: TimeInterval = -.infinity

    private var fallingSince: TimeInterval?
    private var fellReported = false

    private enum Face { case up, down, other }
    private var face: Face?
    private var newFace: (face: Face, since: TimeInterval)?

    private var magneticBaseline: LuaVector?
    private var isMagnetNear = false

    mutating func process(_ sample: LuaMotionSample) -> [LuaMotionTrigger] {
        var found: [LuaMotionTrigger] = []
        if started == nil { started = sample.time }
        rest(sample, &found)
        shake(sample, &found)
        fall(sample, &found)
        turn(sample, &found)
        magnet(sample, &found)
        return found
    }

    /// A table keeps a phone stiller than any hand does, so lying still
    /// tells the two apart.
    private mutating func rest(_ sample: LuaMotionSample, _ found: inout [LuaMotionTrigger]) {
        let time = sample.time
        let force = sample.acceleration.length
        let turning = sample.rotation.length
        if force < 0.15 && turning < 1.5 {
            let since = stillSince ?? time
            stillSince = since
            if !isResting && time - since >= 0.7 {
                isResting = true
                restingGravity = sample.gravity
                movedAt = nil
                if isHeld == true { found.append(.putDown) }
                isHeld = false
            }
        } else {
            stillSince = nil
        }
        if isResting && (force > 0.5 || turning > 10) {
            isResting = false
            movedAt = time
            found.append(.moved)
        }
        if force > 0.15 || turning > 3 { lastDisturbance = time }

        if let movedAt, isHeld == false {
            // In a hand the phone tilts, or never becomes quite still. A
            // knock on the table does neither.
            let tilted = sample.gravity.angle(to: restingGravity) > 12
            let carried = time - movedAt > 1 && time - lastDisturbance < 0.1 && turning > 3
            if tilted || carried {
                isHeld = true
                found.append(.pickedUp)
            }
        }
        // In the hand when the script started.
        if isHeld == nil, !isResting, let started, time - started > 1 { isHeld = true }
    }

    /// Four hard jerks within a second.
    private mutating func shake(_ sample: LuaMotionSample, _ found: inout [LuaMotionTrigger]) {
        let force = sample.acceleration.length
        if isShakePeak {
            if force < 7 { isShakePeak = false }
        } else if force > 13 {
            isShakePeak = true
            shakePeaks.append(sample.time)
        }
        shakePeaks.removeAll { sample.time - $0 > 1 }
        if shakePeaks.count >= 4 && sample.time - lastShake > 1 {
            lastShake = sample.time
            shakePeaks.removeAll()
            found.append(.shaken)
        }
    }

    /// While it falls the phone feels no weight. 0.15 s is a fall of 11 cm.
    private mutating func fall(_ sample: LuaMotionSample, _ found: inout [LuaMotionTrigger]) {
        guard (sample.gravity + sample.acceleration).length < 3 else {
            fallingSince = nil
            fellReported = false
            return
        }
        let since = fallingSince ?? sample.time
        fallingSince = since
        if !fellReported && sample.time - since >= 0.15 {
            fellReported = true
            found.append(.dropped)
        }
    }

    private mutating func turn(_ sample: LuaMotionSample, _ found: inout [LuaMotionTrigger]) {
        let down = sample.gravity.z / max(sample.gravity.length, 0.001)
        let now: Face = down > 0.9 ? .down : down < -0.9 ? .up : .other
        guard now != face else {
            newFace = nil
            return
        }
        guard let candidate = newFace, candidate.face == now else {
            newFace = (now, sample.time)
            return
        }
        guard sample.time - candidate.since >= 0.3 else { return }
        // How it lay when the script started is no news.
        if face != nil {
            if now == .down { found.append(.faceDown) }
            if now == .up { found.append(.faceUp) }
        }
        face = now
        newFace = nil
    }

    /// Turning the phone in the Earth's field changes the reading by up to
    /// about 130 µT; a magnet within a few centimeters by several hundred.
    private mutating func magnet(_ sample: LuaMotionSample, _ found: inout [LuaMotionTrigger]) {
        guard let field = sample.rawMagneticField else { return }
        guard let baseline = magneticBaseline else {
            magneticBaseline = field
            return
        }
        let change = (field - baseline).length
        if isMagnetNear {
            if change < 140 { isMagnetNear = false }
        } else if change > 200 {
            isMagnetNear = true
            found.append(.magnet)
        }
        // Follows slow changes, over about ten seconds. A magnet left in
        // place becomes the normal state.
        magneticBaseline = baseline + (field - baseline) * (1 / (10 * Self.rate))
    }
}
