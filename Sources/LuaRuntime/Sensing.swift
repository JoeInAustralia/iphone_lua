import Foundation

// The `sensors` and `sound` libraries' view of the phone. The package does
// not use Core Motion or the microphone itself: the app gives a
// `LuaMotionSource` and a `LuaMicrophone` that do. Camera.swift is the same
// for `camera`, Vision.swift for `vision`, Steps.swift for steps,
// Surroundings.swift for sensors that do not measure motion,
// Location.swift for `location` and HomeControl.swift for changes of
// accessories.

/// The motion that `sensors` can read. `LuaSurroundingsSensor` has the rest.
public enum LuaSensor: String, Sendable, CaseIterable {
    case acceleration, accelerometer, gravity, rotation, tilt
    case magneticField = "magnetic_field"

    /// The numbers of a reading by name; `nil` when the sample has none.
    func reading(from sample: LuaMotionSample) -> [String: Any]? {
        switch self {
        case .acceleration: return Self.fields(sample.acceleration)
        case .accelerometer: return Self.fields(sample.gravity + sample.acceleration)
        case .gravity: return Self.fields(sample.gravity)
        case .rotation: return Self.fields(sample.rotation)
        case .tilt:
            return ["pitch": rounded(sample.pitch), "roll": rounded(sample.roll), "yaw": rounded(sample.yaw)]
        case .magneticField:
            guard let field = sample.magneticField ?? sample.rawMagneticField else { return nil }
            var fields = Self.fields(field)
            fields["accuracy"] = sample.magneticField == nil ? "uncalibrated" : sample.magneticAccuracy ?? "low"
            return fields
        }
    }

    private static func fields(_ vector: LuaVector) -> [String: Any] {
        ["x": rounded(vector.x), "y": rounded(vector.y), "z": rounded(vector.z), "total": rounded(vector.length)]
    }
}

/// Four decimals: more than the sensors can tell apart.
private func rounded(_ value: Double) -> Double {
    guard value.isFinite else { return 0 }
    return (value * 10_000).rounded() / 10_000
}

/// Delivers what the motion sensors measure.
public protocol LuaMotionSource: Sendable {
    func isAvailable(_ sensor: LuaSensor) -> Bool
    /// Starts sending samples, `rate` a second, to `handler`, on any thread;
    /// when already started, changes the rate and the handler.
    func start(rate: Double, handler: @escaping @Sendable (LuaMotionSample) -> Void) throws
    func stop()
}

/// The microphone, and playing sound files.
public protocol LuaMicrophone: Sendable {
    /// Asks the user for permission, if they have not been asked; returns
    /// whether it is allowed.
    func authorize() async -> Bool
    /// Starts sending what the microphone hears to `handler`, on any
    /// thread, until `stop`. If it `measures`, loudness must be comparable
    /// from one time to the next; otherwise it is only for a recording, which
    /// should be as easy to hear as in other apps.
    func start(measures: Bool, handler: @escaping @Sendable (LuaSoundChunk) -> Void) throws
    func stop()
    /// Writes what the microphone hears to a new file, once started. The
    /// name's extension (`m4a`, `wav` or `caf`) says which kind; its folder is
    /// for this recording alone. What has been heard must not be lost when the
    /// app ends. `onEnd` is called, on a thread of its own, when the recording
    /// ends by itself, as when a call takes the microphone; without an error,
    /// the file is complete.
    func startRecording(to url: URL, onEnd: @escaping @Sendable (Error?) -> Void) throws
    /// Finishes the file.
    func stopRecording() throws
    /// Plays a file; returns when it has finished if `waits`, and once it
    /// has started otherwise. Cancellation stops it.
    func play(_ url: URL, waits: Bool) async throws
    /// Plays a short sound, given as a WAV file, over what is playing.
    func play(_ sound: Data, waits: Bool) async throws
    func stopPlaying()
}

/// A trigger that comes from outside the script, for the `trigger` library.
public enum LuaSignal: String, Sendable, CaseIterable {
    /// The user asked Siri, or a shortcut did.
    case siri
    /// The user tapped a notification of the script, or a button of one.
    case notification
    /// The user tapped the button of one of the script's timers.
    case timer
}

/// What the `sensors`, `sound`, `camera`, `vision`, `location`, `trigger` and
/// (for changes) `homekit` and `smart_home` libraries of
/// one run need from the phone: passes readings and triggers on to the script. Give a new one to each
/// interpreter (`LuaConfiguration.sensing`). `onEvent` receives the events
/// to deliver with `LuaInterpreter.send(_:)`; `LuaInterfaceSession` does so.
public final class LuaSensing: @unchecked Sendable {
    private struct MotionListener {
        enum Kind {
            case readings(LuaSensor, rate: Double)
            case trigger(LuaMotionTrigger)
        }
        var kind: Kind
        var lastTime: TimeInterval?
        var deliver: ([String: Any]) -> Void

        var rate: Double {
            switch kind {
            case .readings(_, let rate): return rate
            case .trigger: return MotionDetector.rate
            }
        }
    }

    private struct SoundListener {
        enum Kind {
            case levels(rate: Double)
            case trigger(SoundDetector)
            case whistle(WhistleDetector)
            case pitch(PitchFollower)
            /// Everything recognized, in `sounds`.
            case sounds(confidence: Double)
            /// One sound by name.
            case sound(WantedSound, SightTracker)

            var isRecognized: Bool {
                switch self {
                case .sounds, .sound: return true
                case .levels, .trigger, .whistle, .pitch: return false
                }
            }
        }
        var kind: Kind
        var power = 0.0
        var peak = 0.0
        var blocks = 0
        var deliver: ([String: Any]) -> Void
    }

    /// What the trigger "sound" listens for.
    private struct WantedSound: Hashable {
        var name: String
        var confidence: Double
    }

    private let motion: (any LuaMotionSource)?
    private let microphone: (any LuaMicrophone)?
    private let recognizer: (any LuaSoundRecognizer)?
    private(set) var camera: CameraService?
    private var sight: VisionService?
    private let steps: StepService?
    private let surroundings: SurroundingsService?
    private let locations: LocationService?
    /// Changes of accessories. `LuaConfiguration.homes` reaches them.
    private let homes = HomeWatchService()
    /// The same for hubs that `LuaConfiguration.smartHomes` reaches.
    private let smartHomes = HomeWatchService()
    private var devices: BluetoothService?
    private let recorder: LuaRecorder
    /// When the times in readings, triggers and touches start.
    public let started: TimeInterval

    /// Guards the listeners. Never held while calling out.
    private let lock = NSLock()
    /// Makes starting and stopping the sources happen in order.
    private let control = NSRecursiveLock()

    private var _onEvent: (@Sendable (LuaInterfaceEvent) -> Void)?
    private var motionListeners: [Int: MotionListener] = [:]
    private var soundListeners: [Int: SoundListener] = [:]
    private var signalListeners: [Int: LuaSignal] = [:]
    private var touchListeners: [Int: LuaTouchGesture] = [:]
    private var _onTouchGesturesChange: (@Sendable () -> Void)?
    private var detector: MotionDetector?
    /// The first yaw since the sensors are on: 0.
    private var forward: Double?
    /// Samples a second that the motion source sends.
    private var sourceRate = 100.0
    private var blocks = SoundBlocks()
    /// While something listens for sounds by name.
    private var soundStream: (any LuaSoundStream)?
    /// When `wait_for` last returned for a sound, and for a whistle, so that
    /// a script that waits in a loop gets one that goes on only once.
    private var waitedSounds: [WantedSound: TimeInterval] = [:]
    private var waitedWhistle: Date?
    private var nextWaiter = -1

    // Guarded by `control`.
    private var motionRate: Double?
    private var microphoneRuns = false
    /// How the microphone was started.
    private var microphoneMeasures = false
    /// Counts the uses, to know whether there was one in the meantime.
    private var motionUses = 0
    private var microphoneUses = 0

    /// How long the sensors stay on after a single reading, so that a
    /// script that reads in a loop does not switch them on and off.
    private static let linger: TimeInterval = 2

    /// Times in readings count from `started`. `vision` looks at pictures: by
    /// default the system's Vision framework, where there is one, and `sounds`
    /// recognizes what the microphone hears, by default the system's Sound
    /// Analysis. Recordings and videos grow in the folder of `recordings`.
    public init(motion: (any LuaMotionSource)?, microphone: (any LuaMicrophone)?,
                camera: (any LuaCameraSource)? = nil,
                pedometer: (any LuaPedometer)? = nil,
                surroundings: (any LuaSurroundingsSource)? = nil,
                location: (any LuaLocationSource)? = nil,
                bluetooth: (any LuaBluetoothRadio)? = nil,
                vision: (any LuaPictureReader)? = LuaSystemVision.reader,
                sounds: (any LuaSoundRecognizer)? = LuaSystemSounds.recognizer,
                recordings: LuaRecordings = LuaRecordings(),
                started: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.motion = motion
        self.microphone = microphone
        recognizer = sounds
        self.started = started
        recorder = LuaRecorder(files: recordings)
        steps = pedometer.map { StepService(source: $0, started: started) }
        self.surroundings = surroundings.map { SurroundingsService(source: $0, started: started) }
        locations = location.map(LocationService.init)
        devices = bluetooth.map { radio in
            BluetoothService(radio: radio, started: started) { [weak self] id, value in
                self?.onEvent?(.sensing("bluetooth", id: id, isReading: false, value: value))
            }
        }
        self.camera = camera.map { source in
            CameraService(source: source, microphone: microphone, recordings: recordings,
                          started: started) { [weak self] id, value in
                self?.onEvent?(.sensing("camera", id: id, isReading: false, value: value))
            }
        }
        sight = vision.map { reader in
            VisionService(reader: reader, camera: self.camera, started: started) { [weak self] id, isReading, value in
                self?.onEvent?(.sensing("vision", id: id, isReading: isReading, value: value))
            }
        }
    }

    /// Receives events for the script, on any thread.
    public var onEvent: (@Sendable (LuaInterfaceEvent) -> Void)? {
        get { lock.withLock { _onEvent } }
        set { lock.withLock { _onEvent = newValue } }
    }

    /// Whether the script waits for readings or triggers, so that it has
    /// not finished when its last line has run.
    public var isListening: Bool {
        camera?.isListening == true || sight?.isListening == true || steps?.isListening == true
            || locations?.isListening == true || homes.isListening || smartHomes.isListening
            || devices?.isListening == true || surroundings?.isListening == true
            || lock.withLock {
                motionListeners.keys.contains { $0 > 0 } || soundListeners.keys.contains { $0 > 0 }
                    || !signalListeners.isEmpty
            }
    }

    /// The gestures that count as triggers. They do not count for
    /// `isListening`: there must be something on the screen to touch, and
    /// the script ends with that.
    public var touchGestures: Set<LuaTouchGesture> { lock.withLock { Set(touchListeners.values) } }

    /// Called, on any thread, when `touchGestures` may have changed.
    public var onTouchGesturesChange: (@Sendable () -> Void)? {
        get { lock.withLock { _onTouchGesturesChange } }
        set { lock.withLock { _onTouchGesturesChange = newValue } }
    }

    private func setTouchListener(_ id: Int, _ gesture: LuaTouchGesture?) {
        let (changed, notify) = lock.withLock {
            let changed = touchListeners[id] != gesture
            touchListeners[id] = gesture
            return (changed, _onTouchGesturesChange)
        }
        if changed { notify?() }
    }

    /// The person made this gesture. Does nothing when it is no trigger.
    public func touched(_ gesture: LuaTouchGesture) {
        let time = rounded(ProcessInfo.processInfo.systemUptime - started)
        let ids = lock.withLock { touchListeners.filter { $0.value == gesture }.keys.sorted() }
        for id in ids {
            send("trigger", id, isReading: false)(["time": time, "fingers": Double(gesture.fingers)])
        }
    }

    /// Whether the script waits for this signal.
    public func isListening(for signal: LuaSignal) -> Bool {
        lock.withLock { signalListeners.values.contains(signal) }
    }

    /// Passes a signal on to the script, with more about it in `fields`.
    /// Does nothing when the script does not wait for it.
    public func signal(_ signal: LuaSignal, fields: [String: String] = [:]) {
        let time = rounded(ProcessInfo.processInfo.systemUptime - started)
        let ids = lock.withLock { signalListeners.filter { $0.value == signal }.keys.sorted() }
        var event: [String: Any] = fields
        event["time"] = time
        for id in ids { send("trigger", id, isReading: false)(event) }
    }

    /// The script can take events now. `LuaInterfaceSession` calls this.
    public func eventsStarted() { surroundings?.eventsStarted() }

    /// Stops everything: the script has ended.
    public func stop() {
        sight?.stop()
        camera?.stop()
        steps?.stop()
        surroundings?.stop()
        locations?.stop()
        homes.stop()
        smartHomes.stop()
        devices?.stop()
        control.lock()
        defer { control.unlock() }
        let stream = lock.withLock {
            motionListeners.removeAll()
            soundListeners.removeAll()
            defer { soundStream = nil }
            signalListeners.removeAll()
            touchListeners.removeAll()
            detector = nil
            return soundStream
        }
        stream?.stop()
        motionUses += 1
        microphoneUses += 1
        if motionRate != nil {
            motionRate = nil
            motion?.stop()
        }
        if let draft = recorder.draft { _ = finishRecording(draft) }
        microphone?.stopPlaying()
        if microphoneRuns {
            microphoneRuns = false
            microphone?.stop()
        }
    }

    /// Switches the camera on for a view that shows its picture. Returns
    /// what to give to `closeCameraPreview`.
    public func openCameraPreview() async throws -> Int {
        guard let camera else { throw LuaServiceError("the camera is not available here", .unavailable) }
        return try await camera.openPreview()
    }

    public func closeCameraPreview(_ id: Int) { camera?.closePreview(id) }

    // MARK: Motion

    private func receive(_ sample: LuaMotionSample) {
        var sample = sample
        var deliveries: [() -> Void] = []
        lock.withLock {
            let forward = self.forward ?? sample.yaw
            self.forward = forward
            sample.yaw = LuaAngle.turn(sample.yaw - forward)
            sample.roll = LuaAngle.turn(sample.roll)
            let time = rounded(sample.time - started)
            let found = detector?.process(sample) ?? []
            for (id, var listener) in motionListeners {
                let deliver = listener.deliver
                switch listener.kind {
                case .trigger(let trigger):
                    if found.contains(trigger) { deliveries.append { deliver(["time": time]) } }
                case .readings(let sensor, let rate):
                    // The source may be faster than this listener wants.
                    if let last = listener.lastTime, sample.time - last < 1 / rate - 0.5 / sourceRate { continue }
                    guard var reading = sensor.reading(from: sample) else { continue }
                    // Keeps the rate right on average.
                    let next = (listener.lastTime ?? sample.time) + 1 / rate
                    listener.lastTime = abs(next - sample.time) < 0.5 / rate ? next : sample.time
                    motionListeners[id] = listener
                    reading["time"] = time
                    deliveries.append { deliver(reading) }
                }
            }
        }
        deliveries.forEach { $0() }
    }

    private func addMotionListener(_ id: Int, _ kind: MotionListener.Kind,
                                   deliver: @escaping ([String: Any]) -> Void) throws {
        control.lock()
        defer { control.unlock() }
        guard let motion else { throw LuaServiceError("the sensors are not available here", .unavailable) }
        motionUses += 1
        lock.withLock {
            motionListeners[id] = MotionListener(kind: kind, deliver: deliver)
            if case .trigger = kind, detector == nil { detector = MotionDetector() }
        }
        do {
            try adjustMotion(motion)
        } catch {
            lock.withLock { motionListeners[id] = nil }
            throw error
        }
    }

    private func removeMotionListener(_ id: Int) {
        control.lock()
        defer { control.unlock() }
        let isEmpty: Bool? = lock.withLock {
            guard motionListeners.removeValue(forKey: id) != nil else { return nil }
            let hasTriggers = motionListeners.values.contains { if case .trigger = $0.kind { true } else { false } }
            if !hasTriggers { detector = nil }
            return motionListeners.isEmpty
        }
        guard let isEmpty, let motion else { return }
        guard isEmpty else {
            try? adjustMotion(motion)
            return
        }
        let uses = motionUses
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.linger) { [weak self] in
            guard let self else { return }
            control.lock()
            defer { control.unlock() }
            guard motionUses == uses, motionRate != nil else { return }
            motionRate = nil
            motion.stop()
        }
    }

    /// Makes the source as fast as the fastest listener needs.
    private func adjustMotion(_ motion: any LuaMotionSource) throws {
        let rate = lock.withLock { motionListeners.values.map(\.rate).max() } ?? 10
        guard rate != motionRate else { return }
        if motionRate == nil { lock.withLock { forward = nil } }
        try motion.start(rate: rate) { [weak self] in self?.receive($0) }
        motionRate = rate
        lock.withLock { sourceRate = rate }
    }

    // MARK: Sound

    private func receive(_ chunk: LuaSoundChunk) {
        var deliveries: [() -> Void] = []
        let stream = lock.withLock {
            for block in blocks.add(chunk) {
                let time = rounded(block.time - started)
                for (id, var listener) in soundListeners {
                    let deliver = listener.deliver
                    switch listener.kind {
                    case .trigger(var detector):
                        if let heard = detector.process(block) {
                            let event = ["time": rounded(heard.time - started), "level": rounded(heard.level)]
                            deliveries.append { deliver(event) }
                        }
                        listener.kind = .trigger(detector)
                    case .levels(let rate):
                        listener.power += block.power
                        listener.peak = max(listener.peak, block.peak)
                        listener.blocks += 1
                        if Double(listener.blocks) * SoundBlock.duration >= 1 / rate - SoundBlock.duration / 2 {
                            let level = SoundBlock.decibels(power: listener.power / Double(listener.blocks))
                            let reading = ["time": time, "level": rounded(level),
                                           "peak": rounded(SoundBlock.decibels(peak: listener.peak))]
                            listener.power = 0
                            listener.peak = 0
                            listener.blocks = 0
                            deliveries.append { deliver(reading) }
                        }
                    case .whistle, .pitch, .sounds, .sound: continue
                    }
                    soundListeners[id] = listener
                }
            }
            for (id, var listener) in soundListeners {
                let deliver = listener.deliver
                switch listener.kind {
                case .whistle(var detector):
                    for whistle in detector.add(chunk) {
                        var event = whistle.pitch.fields
                        event["time"] = rounded(whistle.time - started)
                        event["level"] = rounded(whistle.level)
                        deliveries.append { [event] in deliver(event) }
                    }
                    listener.kind = .whistle(detector)
                case .pitch(var follower):
                    for found in follower.add(chunk) {
                        var reading = found.pitch?.fields ?? [:]
                        reading["time"] = rounded(found.time - started)
                        reading["level"] = rounded(found.level)
                        deliveries.append { [reading] in deliver(reading) }
                    }
                    listener.kind = .pitch(follower)
                case .levels, .trigger, .sounds, .sound: continue
                }
                soundListeners[id] = listener
            }
            return soundStream
        }
        stream?.hear(chunk)
        deliveries.forEach { $0() }
    }

    /// What a part of the sound may be, from the recognizer.
    private func recognized(_ guesses: [LuaSoundGuess], at time: TimeInterval) {
        var deliveries: [() -> Void] = []
        lock.withLock {
            for (id, var listener) in soundListeners {
                let deliver = listener.deliver
                switch listener.kind {
                case .sounds(let confidence):
                    let list = SoundGuesses.list(guesses, atLeast: confidence)
                    deliveries.append { deliver(["sounds": list]) }
                case .sound(let wanted, var tracker):
                    let guess = guesses.first { $0.name == wanted.name && $0.confidence >= wanted.confidence }
                    let isNew = tracker.update(guess != nil, at: time)
                    listener.kind = .sound(wanted, tracker)
                    soundListeners[id] = listener
                    if id < 0, guess != nil { waitedSounds[wanted] = time }
                    guard isNew, let guess else { continue }
                    var event = SoundGuesses.fields(guess)
                    event["time"] = rounded(time - started)
                    deliveries.append { [event] in deliver(event) }
                case .levels, .trigger, .whistle, .pitch: continue
                }
            }
        }
        deliveries.forEach { $0() }
    }

    /// Needs `control`. A microphone in use goes on as it is; `isIdle` says
    /// that it is only still on.
    private func startMicrophone(_ microphone: any LuaMicrophone, measures: Bool, isIdle: Bool) throws {
        microphoneUses += 1
        if microphoneRuns {
            guard isIdle, microphoneMeasures != measures else { return }
            microphoneRuns = false
            microphone.stop()
        }
        lock.withLock { blocks = SoundBlocks() }
        try microphone.start(measures: measures) { [weak self] in self?.receive($0) }
        microphoneRuns = true
        microphoneMeasures = measures
    }

    /// Switches the microphone off at once if it is only still on, before
    /// something plays: iOS plays much more quietly while it is on.
    func freeLoudspeaker() {
        control.lock()
        defer { control.unlock() }
        guard microphoneRuns, !recorder.isRecording, lock.withLock({ soundListeners.isEmpty }) else { return }
        microphoneUses += 1
        microphoneRuns = false
        microphone?.stop()
    }

    /// Switches the microphone off soon, unless something uses it again.
    private func releaseMicrophone(_ microphone: any LuaMicrophone) {
        guard !recorder.isRecording, lock.withLock({ soundListeners.isEmpty }) else { return }
        let uses = microphoneUses
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.linger) { [weak self] in
            guard let self else { return }
            control.lock()
            defer { control.unlock() }
            guard microphoneUses == uses, microphoneRuns else { return }
            microphoneRuns = false
            microphone.stop()
        }
    }

    /// Finishes the recording's file. Needs `control`.
    private func finishRecording(_ draft: LuaRecordings.Draft) -> Result<String, LuaServiceError>? {
        do {
            try microphone?.stopRecording()
            return recorder.end(draft)
        } catch {
            return recorder.end(draft, error: error)
        }
    }

    private func addSoundListener(_ id: Int, _ kind: SoundListener.Kind, microphone: any LuaMicrophone,
                                  deliver: @escaping ([String: Any]) -> Void) throws {
        control.lock()
        defer { control.unlock() }
        if kind.isRecognized, lock.withLock({ soundStream == nil }) {
            let stream = try requireRecognizer().listen { [weak self] time, guesses in
                self?.recognized(guesses, at: time)
            }
            lock.withLock { soundStream = stream }
        }
        do {
            try startMicrophone(microphone, measures: true,
                                isIdle: !recorder.isRecording && lock.withLock { soundListeners.isEmpty })
        } catch {
            releaseSoundStream()
            throw error
        }
        lock.withLock { soundListeners[id] = SoundListener(kind: kind, deliver: deliver) }
    }

    private func requireRecognizer() throws -> any LuaSoundRecognizer {
        guard let recognizer else { throw LuaServiceError("sounds cannot be recognized here", .unavailable) }
        return recognizer
    }

    /// Ends recognizing when nothing listens for sounds by name.
    private func releaseSoundStream() {
        let stream: (any LuaSoundStream)? = lock.withLock {
            guard !soundListeners.values.contains(where: \.kind.isRecognized) else { return nil }
            defer { soundStream = nil }
            return soundStream
        }
        stream?.stop()
    }

    private func removeSoundListener(_ id: Int) {
        control.lock()
        defer { control.unlock() }
        guard lock.withLock({ soundListeners.removeValue(forKey: id) }) != nil, let microphone else { return }
        releaseSoundStream()
        releaseMicrophone(microphone)
    }

    // MARK: Requests

    private func newWaiter() -> Int {
        lock.withLock {
            nextWaiter -= 1
            return nextWaiter
        }
    }

    private func send(_ library: String, _ id: Int, isReading: Bool) -> ([String: Any]) -> Void {
        { [weak self] value in
            self?.onEvent?(.sensing(library, id: id, isReading: isReading, value: value))
        }
    }

    private func number(_ request: [String: Any], _ name: String) -> Double? { HostBridge.number(request[name]) }

    func sensors(_ call: String, _ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        let id = Int(number(request, "id") ?? 0)
        func sensor() throws -> LuaSensor {
            let name = request["sensor"] as? String ?? ""
            guard let sensor = LuaSensor(rawValue: name) else { throw LuaServiceError("there is no sensor '\(name)'") }
            guard let motion else { throw LuaServiceError("the sensors are not available here", .unavailable) }
            guard motion.isAvailable(sensor) else {
                throw LuaServiceError("this device cannot measure '\(name)'", .unsupported)
            }
            return sensor
        }
        func trigger() throws -> LuaMotionTrigger {
            let name = request["trigger"] as? String ?? ""
            guard let trigger = LuaMotionTrigger(rawValue: name) else {
                throw LuaServiceError("there is no trigger '\(name)'")
            }
            guard let motion else { throw LuaServiceError("the sensors are not available here", .unavailable) }
            guard motion.isAvailable(trigger == .magnet ? .magneticField : .acceleration) else {
                throw LuaServiceError("this device cannot feel '\(name)'", .unsupported)
            }
            return trigger
        }
        if call != "stop", SurroundingsService.knows(sensor: request["sensor"] as? String,
                                                     trigger: request["trigger"] as? String) {
            guard let surroundings else {
                if call == "available" { return Answer(value: false) }
                throw LuaServiceError("the sensors are not available here", .unavailable)
            }
            let emit: ((Int, Bool, [String: Any]) -> Void)? = onEvent == nil ? nil : { [weak self] id, isReading, value in
                self?.send("sensors", id, isReading: isReading)(value)
            }
            return try surroundings.handle(call, request, keepGoing: keepGoing, emit: emit)
        }
        let isSteps = request["trigger"] as? String == "steps"
        let every = Int(number(request, "every") ?? 1)
        switch call {
        case "steps":
            return try stepService().steps(from: number(request, "from"), to: number(request, "to"),
                                           keepGoing: keepGoing)
        case "on" where isSteps:
            try requireEvents("the trigger 'steps'")
            try stepService().add(id, every: every, keepGoing: keepGoing,
                                  deliver: send("sensors", id, isReading: false))
            return Answer()
        case "wait" where isSteps:
            return Answer(value: try stepService().wait(every: every, atMost: number(request, "timeout"),
                                                        keepGoing: keepGoing))
        case "available":
            let sensor = LuaSensor(rawValue: request["sensor"] as? String ?? "")
            return Answer(value: sensor.map { motion?.isAvailable($0) ?? false } ?? false)
        case "read", "record":
            let sensor = try sensor()
            let seconds = call == "read" ? 0 : number(request, "seconds") ?? 5
            let rate = call == "read" ? 50 : number(request, "rate") ?? 50
            let inbox = Inbox { $0.count > 0 && Inbox.span($0) >= seconds - 0.5 / rate }
            let waiter = newWaiter()
            try addMotionListener(waiter, .readings(sensor, rate: rate), deliver: inbox.add)
            defer { removeMotionListener(waiter) }
            try inbox.wait(atMost: seconds + 3, keepGoing: keepGoing)
            let readings = inbox.all
            guard let first = readings.first else {
                return .failure("no reading from '\(sensor.rawValue)'; the app must be open on screen", .unavailable)
            }
            if call == "read" { return Answer(value: first) }
            return Answer(value: readings)
        case "watch":
            try addMotionListener(id, .readings(try sensor(), rate: number(request, "rate") ?? 10),
                                  deliver: send("sensors", id, isReading: true))
            return Answer()
        case "on":
            try addMotionListener(id, .trigger(try trigger()), deliver: send("sensors", id, isReading: false))
            return Answer()
        case "wait":
            let inbox = Inbox { !$0.isEmpty }
            let waiter = newWaiter()
            try addMotionListener(waiter, .trigger(try trigger()), deliver: inbox.add)
            defer { removeMotionListener(waiter) }
            try inbox.wait(atMost: number(request, "timeout"), keepGoing: keepGoing)
            return Answer(value: inbox.all.first)
        case "stop":
            removeMotionListener(id)
            steps?.remove(id)
            surroundings?.remove(id)
            return Answer()
        default:
            return .failure("unknown sensors call '\(call)'")
        }
    }

    private func stepService() throws -> StepService {
        guard let steps else { throw LuaServiceError("steps are not available here", .unavailable) }
        return steps
    }

    /// Nothing takes the events of scripts that run out of sight.
    private func requireEvents(_ what: String) throws {
        guard onEvent != nil else { throw LuaServiceError("\(what) only works in a script on screen", .unavailable) }
    }

    func location(_ call: String, _ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        guard let locations else { return .failure("the location is not available here", .unavailable) }
        let emit: ((Int, [String: Any]) -> Void)? = onEvent == nil ? nil : { [weak self] id, value in
            self?.send("location", id, isReading: true)(value)
        }
        return try locations.handle(call, request, keepGoing: keepGoing, emit: emit)
    }

    static let noBluetooth = "Bluetooth only works in a script on screen"

    func bluetooth(_ call: String, _ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        guard let devices else { return .failure(Self.noBluetooth, .unavailable) }
        return try devices.handle(call, request, canListen: onEvent != nil, keepGoing: keepGoing)
    }

    func vision(_ call: String, _ request: [String: Any], payload: Data?, keepGoing: () -> Bool) throws -> Answer {
        guard let sight else { return .failure("vision is not available here", .unavailable) }
        return try sight.handle(call, request, payload: payload, isOnScreen: onEvent != nil, keepGoing: keepGoing)
    }

    func homeWatches(of library: String) -> HomeWatchService { library == "homekit" ? homes : smartHomes }

    /// Whether the script waits for changes that a smart home hub reports.
    public var isListeningToSmartHome: Bool { smartHomes.isListening }

    func watchHome(_ request: [String: Any], library: String, controller: any LuaHomeController,
                   keepGoing: () -> Bool) throws -> Answer {
        guard onEvent != nil else { return .failure(HostBridge.needsScreen, .unavailable) }
        let id = Int(number(request, "id") ?? 0)
        let send = send(library, id, isReading: false)
        let started = started
        try homeWatches(of: library).add(id, characteristic: request["characteristic"] as? String ?? "",
                      isMomentary: request["momentary"] as? Bool ?? false,
                      isWritable: request["writable"] as? Bool ?? false,
                      controller: controller, keepGoing: keepGoing) { value, previous in
            var event: [String: Any] = ["value": value.any,
                                        "time": rounded(ProcessInfo.processInfo.systemUptime - started)]
            event["previous"] = previous?.any
            send(event)
        }
        return Answer()
    }

    func trigger(_ call: String, _ request: [String: Any]) throws -> Answer {
        let id = Int(number(request, "id") ?? 0)
        switch call {
        case "on":
            guard onEvent != nil else {
                return .failure("signals from outside the script are not available here", .unavailable)
            }
            let name = request["trigger"] as? String ?? ""
            if let touch = LuaTouchTrigger(rawValue: name) {
                setTouchListener(id, LuaTouchGesture(touch, fingers: Int(number(request, "fingers") ?? 1)))
                return Answer()
            }
            guard let signal = LuaSignal(rawValue: name) else {
                throw LuaServiceError("there is no trigger '\(name)'")
            }
            lock.withLock { signalListeners[id] = signal }
            return Answer()
        case "stop":
            lock.withLock { signalListeners[id] = nil }
            setTouchListener(id, nil)
            return Answer()
        default:
            return .failure("unknown trigger call '\(call)'")
        }
    }

    func sound(_ call: String, _ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        // These need no microphone.
        switch call {
        case "names":
            let recognizer = try requireRecognizer()
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { try await recognizer.names() })
        case "classify" where request["path"] != nil:
            let recognizer = try requireRecognizer()
            let url = URL(fileURLWithPath: request["path"] as? String ?? "")
            guard FileManager.default.fileExists(atPath: url.path) else {
                return .failure("\(request["name"] as? String ?? url.path): no such file", .notFound)
            }
            let parts = try HostBridge.wait(keepGoing: keepGoing) { try await recognizer.recognize(url) }
            return Answer(value: SoundGuesses.list(SoundGuesses.best(parts), atLeast: number(request, "confidence")
                                                       ?? SoundGuesses.lowestListed))
        default:
            break
        }
        guard let microphone else { return .failure("sound is not available here", .unavailable) }
        let id = Int(number(request, "id") ?? 0)
        let name = request["name"] as? String ?? ""
        let url = URL(fileURLWithPath: request["path"] as? String ?? "")
        func authorize() throws {
            guard try HostBridge.wait(keepGoing: keepGoing, { await microphone.authorize() }) else {
                throw LuaServiceError("this app may not use the microphone; allow it in Settings, under Privacy & Security", .permissionDenied)
            }
        }
        func trigger(waits: Bool) throws -> SoundListener.Kind {
            let name = request["trigger"] as? String ?? ""
            if name == "whistle" {
                let goesOn = waits && lock.withLock { waitedWhistle }.map { -$0.timeIntervalSinceNow < 0.5 } ?? false
                return .whistle(WhistleDetector(threshold: number(request, "level") ?? -45, goesOn: goesOn))
            }
            if name == "sound" {
                let recognizer = try requireRecognizer()
                let wanted = WantedSound(name: SoundGuesses.plainName(request["name"] as? String ?? ""),
                                         confidence: number(request, "confidence") ?? SoundGuesses.lowestTrigger)
                guard try HostBridge.wait(keepGoing: keepGoing, { try await recognizer.names() }).contains(wanted.name) else {
                    throw LuaServiceError("there is no sound '\(wanted.name)'; sound.names lists those there are")
                }
                let last = waits ? lock.withLock { waitedSounds[wanted] } : nil
                return .sound(wanted, SightTracker(gap: number(request, "gap") ?? VisionService.standardGap, lastSeen: last))
            }
            guard let trigger = LuaSoundTrigger(rawValue: name) else {
                throw LuaServiceError("there is no sound trigger '\(name)'")
            }
            return .trigger(SoundDetector(trigger, threshold: number(request, "level") ?? -30))
        }
        func follower(rate: Double) -> PitchFollower {
            PitchFollower(rate: rate, threshold: number(request, "level") ?? PitchFollower.quietest)
        }
        func startRecording() throws {
            guard ["m4a", "wav", "caf"].contains(url.pathExtension.lowercased()) else {
                throw LuaServiceError("\(name): the name must end in .m4a, .wav or .caf")
            }
            try authorize()
            control.lock()
            defer { control.unlock() }
            let draft = try recorder.begin(url, name: name, overwrites: request["overwrite"] as? Bool ?? false)
            do {
                try startMicrophone(microphone, measures: false, isIdle: lock.withLock { soundListeners.isEmpty })
                // The file is finished even if this object is gone.
                try microphone.startRecording(to: draft.file) { [recorder, weak self] error in
                    guard recorder.end(draft, error: error, byItself: true) != nil, let self else { return }
                    self.control.lock()
                    defer { self.control.unlock() }
                    self.releaseMicrophone(microphone)
                }
            } catch {
                recorder.abandon(draft)
                releaseMicrophone(microphone)
                throw error
            }
        }
        func stopRecording() throws -> Answer {
            control.lock()
            defer { control.unlock() }
            defer { releaseMicrophone(microphone) }
            return try recorder.answer(recorder.draft.flatMap(finishRecording))
        }

        switch call {
        case "authorize":
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { await microphone.authorize() })
        case "new_name":
            return Answer(value: CameraService.newName("Recording", "m4a",
                                                       in: URL(fileURLWithPath: request["folder"] as? String ?? "")))
        case "level", "wait":
            let isLevel = call == "level"
            let kind = isLevel ? SoundListener.Kind.levels(rate: 10) : try trigger(waits: true)
            try authorize()
            let inbox = Inbox { !$0.isEmpty }
            let waiter = newWaiter()
            try addSoundListener(waiter, kind, microphone: microphone, deliver: inbox.add)
            defer { removeSoundListener(waiter) }
            try inbox.wait(atMost: isLevel ? 3 : number(request, "timeout"), keepGoing: keepGoing)
            guard isLevel else {
                if case .whistle = kind, !inbox.all.isEmpty { lock.withLock { waitedWhistle = Date() } }
                return Answer(value: inbox.all.first)
            }
            guard let level = inbox.all.first?["level"] else { return .failure("the microphone gave no sound", .unavailable) }
            return Answer(value: level)
        case "pitch":
            try authorize()
            // Of half a second, the clearest moment.
            let inbox = Inbox { $0.count >= 10 }
            let waiter = newWaiter()
            try addSoundListener(waiter, .pitch(follower(rate: 20)), microphone: microphone, deliver: inbox.add)
            defer { removeSoundListener(waiter) }
            try inbox.wait(atMost: 3, keepGoing: keepGoing)
            guard !inbox.all.isEmpty else { return .failure("the microphone gave no sound", .unavailable) }
            return Answer(value: Self.typicalPitch(inbox.all))
        case "watch_pitch":
            try authorize()
            try addSoundListener(id, .pitch(follower(rate: number(request, "rate") ?? 10)), microphone: microphone,
                                 deliver: send("sound", id, isReading: true))
            return Answer()
        case "classify":
            let lowest = number(request, "confidence") ?? SoundGuesses.lowestListed
            let seconds = number(request, "seconds") ?? 3
            _ = try requireRecognizer()
            try authorize()
            let count = max(1, Int(((seconds - SoundGuesses.window) / SoundGuesses.step).rounded()) + 1)
            let inbox = Inbox { $0.count >= count }
            let waiter = newWaiter()
            try addSoundListener(waiter, .sounds(confidence: lowest), microphone: microphone, deliver: inbox.add)
            defer { removeSoundListener(waiter) }
            // The first use takes a moment longer.
            try inbox.wait(atMost: seconds + 10, keepGoing: keepGoing)
            guard !inbox.all.isEmpty else { return .failure("the microphone gave no sound", .unavailable) }
            let parts = inbox.all.map { part in
                (part["sounds"] as? [[String: Any]] ?? []).map {
                    LuaSoundGuess(name: $0["name"] as? String ?? "", confidence: $0["confidence"] as? Double ?? 0)
                }
            }
            return Answer(value: SoundGuesses.list(SoundGuesses.best(parts), atLeast: lowest))
        case "watch_sounds":
            _ = try requireRecognizer()
            try authorize()
            try addSoundListener(id, .sounds(confidence: number(request, "confidence") ?? SoundGuesses.lowestListed),
                                 microphone: microphone) { [weak self] reading in
                self?.onEvent?(.sensing("sound", id: id, isReading: true, value: reading["sounds"] ?? []))
            }
            return Answer()
        case "watch":
            try authorize()
            try addSoundListener(id, .levels(rate: number(request, "rate") ?? 10), microphone: microphone,
                                 deliver: send("sound", id, isReading: true))
            return Answer()
        case "on":
            let kind = try trigger(waits: false)
            try authorize()
            try addSoundListener(id, kind, microphone: microphone, deliver: send("sound", id, isReading: false))
            return Answer()
        case "stop":
            removeSoundListener(id)
            return Answer()
        case "record":
            try startRecording()
            do {
                try Inbox { _ in false }.wait(atMost: number(request, "seconds") ?? 5, keepGoing: keepGoing)
            } catch {
                _ = try? stopRecording()
                throw error
            }
            return try stopRecording()
        case "start_recording":
            try startRecording()
            return Answer(value: name)
        case "recording":
            return Answer(value: recorder.state)
        case "stop_recording":
            return try stopRecording()
        case "play":
            guard FileManager.default.fileExists(atPath: url.path) else { return .failure("\(name): no such file", .notFound) }
            let waits = request["wait"] as? Bool ?? true
            freeLoudspeaker()
            do {
                try HostBridge.wait(keepGoing: keepGoing) { try await microphone.play(url, waits: waits) }
            } catch let error as Stopped {
                throw error
            } catch {
                return .failure("\(name): cannot be played", .readFailed)
            }
            return Answer()
        case "beep":
            let sound = try LuaTone(request).wav()
            let waits = request["wait"] as? Bool ?? true
            freeLoudspeaker()
            try HostBridge.wait(keepGoing: keepGoing) { try await microphone.play(sound, waits: waits) }
            return Answer()
        case "stop_playing":
            microphone.stopPlaying()
            return Answer()
        default:
            return .failure("unknown sound call '\(call)'")
        }
    }
}

extension LuaSensing {
    /// The reading whose pitch is in the middle of them all; `nil` when most
    /// have none.
    fileprivate static func typicalPitch(_ readings: [[String: Any]]) -> [String: Any]? {
        func pitch(_ reading: [String: Any]) -> Double { reading["pitch"] as? Double ?? 0 }
        let found = readings.filter { $0["pitch"] != nil }.sorted { pitch($0) < pitch($1) }
        return found.count * 2 >= readings.count ? found[found.count / 2] : nil
    }
}

/// Collects readings for a script that waits for them.
final class Inbox: @unchecked Sendable {
    private let arrived = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var readings: [[String: Any]] = []
    private var done = false
    private let isEnough: ([[String: Any]]) -> Bool

    init(isEnough: @escaping ([[String: Any]]) -> Bool) { self.isEnough = isEnough }

    private var isDone: Bool { lock.withLock { done } }
    var all: [[String: Any]] { lock.withLock { readings } }

    func add(_ reading: [String: Any]) {
        let finished = lock.withLock {
            guard !done else { return false }
            readings.append(reading)
            done = isEnough(readings)
            return done
        }
        if finished { arrived.signal() }
    }

    /// Waits until there is enough, at most `seconds`; throws when the script
    /// has been stopped.
    func wait(atMost seconds: TimeInterval?, keepGoing: () -> Bool) throws {
        let deadline = seconds.map { Date().addingTimeInterval($0) }
        while !isDone {
            guard keepGoing() else { throw Stopped() }
            var step = 0.05
            if let deadline {
                let left = deadline.timeIntervalSinceNow
                if left <= 0 { return }
                step = min(step, left)
            }
            _ = arrived.wait(timeout: .now() + step)
        }
    }

    /// Seconds from the first reading to the last.
    static func span(_ readings: [[String: Any]]) -> TimeInterval {
        (readings.last?["time"] as? Double ?? 0) - (readings.first?["time"] as? Double ?? 0)
    }
}

extension LuaInterfaceEvent {
    /// A reading or a trigger for the listener `id` of `sensors`, `sound`,
    /// `camera`, `vision`, `location`, `homekit`, `smart_home` or `trigger`.
    static func sensing(_ library: String, id: Int, isReading: Bool, value: Any) -> Self {
        func converted(_ value: Any) -> LuaWidgetValue? {
            switch value {
            case let flag as Bool: return .boolean(flag)
            case let number as Double: return .number(number)
            case let text as String: return .string(text)
            case let list as [Any]: return .array(list.compactMap(converted))
            case let fields as [String: Any]: return .object(fields.compactMapValues(converted))
            default: return nil
            }
        }
        var event = Self(["event": .string(isReading ? "reading" : "trigger"), "id": .number(Double(id)),
                          "value": converted(value) ?? .null])
        event.library = library
        return event
    }
}

// MARK: - Capabilities

extension LuaSensing {
    /// Whether the script of this run was given what it needs for this.
    func offers(_ capability: LuaCapability) -> Bool {
        switch capability {
        case .activity, .battery, .compass, .head, .pressure, .proximity: return surroundings != nil
        case .motion, .magneticField: return motion != nil
        case .liveSensors: return motion != nil || surroundings != nil
        case .liveSteps, .stepHistory: return steps != nil
        case .addresses, .location, .locationUpdates: return locations != nil
        case .bluetooth, .bluetoothAdvertising: return devices != nil
        case .camera, .torch, .frontDepth, .backDepth, .photoLibrary: return camera != nil
        case .microphone: return microphone != nil
        case .vision: return sight != nil
        case .triggers: return onEvent != nil
        default: return false
        }
    }
}
