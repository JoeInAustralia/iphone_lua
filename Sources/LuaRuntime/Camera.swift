import CLua
import Foundation

// The `camera` library's view of the phone. The package does not use
// AVFoundation itself: the app gives a `LuaCameraSource` that does.

/// What `camera.set` chooses. `nil` leaves a setting to the phone.
public struct LuaCameraSettings: Sendable, Equatable {
    public enum Position: String, Sendable { case back, front }
    public enum Flash: String, Sendable { case auto, on, off }

    public var position = Position.back
    /// As the Camera app counts: 1 is the main lens, 0.5 the ultra wide one.
    public var zoom = 1.0
    public var flash = Flash.auto
    /// The brightness of the light, from 0 (off) to 1.
    public var torch = 0.0
    /// Makes pictures lighter or darker than the phone would, in stops.
    public var exposure = 0.0
    /// From 0 (near) to 1 (far).
    public var focus: Double?
    /// The place that focus and exposure go by, as a fraction of the picture
    /// from the top left; `nil` for the whole picture.
    public var focusPoint: LuaPicturePoint?
    /// In seconds.
    public var shutter: Double?
    public var iso: Double?
    /// In kelvin.
    public var whiteBalance: Double?

    public init() {}

    /// Whether a setting is chosen that only a single lens can have, not the
    /// phone's combination of lenses.
    public var isManual: Bool { focus != nil || shutter != nil || iso != nil || whiteBalance != nil }
}

/// A place in a picture, as a fraction of it from the top left.
public struct LuaPicturePoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    /// Where this was before the picture was turned clockwise by a multiple
    /// of 90 degrees, as `LuaCameraFrame.rotated(by:)` does: camera sensors
    /// lie on their side when the phone is upright.
    public func beforeRotation(by degrees: Int) -> LuaPicturePoint {
        let turns = ((degrees / 90) % 4 + 4) % 4
        return (0..<turns).reduce(self) { point, _ in LuaPicturePoint(x: point.y, y: 1 - point.x) }
    }
}

/// A barcode in the camera's view.
public struct LuaBarcode: Sendable, Equatable {
    public var text: String
    /// Such as `qr` or `ean13`.
    public var kind: String
    /// The center, as a fraction of the picture from the top left.
    public var x: Double
    public var y: Double

    public init(text: String, kind: String, x: Double, y: Double) {
        self.text = text
        self.kind = kind
        self.x = x
        self.y = y
    }
}

/// How the camera takes its pictures at the moment, from which follows how
/// bright a place is that looks neither light nor dark in them.
public struct LuaCameraExposure: Sendable, Equatable {
    /// The f-number of the lens.
    public var aperture: Double
    /// In seconds.
    public var shutter: Double
    public var iso: Double

    public init(aperture: Double, shutter: Double, iso: Double) {
        self.aperture = aperture
        self.shutter = shutter
        self.iso = iso
    }

    /// The light, in lux, that makes a medium gray surface medium gray in the
    /// picture: 250 is the usual calibration of light meters.
    var middleGray: Double? {
        let lux = 250 * aperture * aperture / (shutter * iso)
        return lux.isFinite && lux > 0 ? lux : nil
    }
}

/// What the camera sees at one moment: a coarse grid of brightness, from
/// which movement shows, and the barcodes in view.
public struct LuaCameraFrame: Sendable, Equatable {
    /// Seconds, on the same clock as `ProcessInfo.systemUptime`.
    public var time: TimeInterval
    /// The size of the grid.
    public var width: Int
    public var height: Int
    /// `width * height` values, row by row from the top left.
    public var brightness: [UInt8]
    public var barcodes: [LuaBarcode]
    /// `nil` when the camera does not say.
    public var exposure: LuaCameraExposure?
    /// False while a camera that has just come on, or been set differently,
    /// still adapts to the light.
    public var isSettled: Bool

    public init(time: TimeInterval, width: Int, height: Int, brightness: [UInt8], barcodes: [LuaBarcode] = [],
                exposure: LuaCameraExposure? = nil, isSettled: Bool = true) {
        precondition(brightness.count == width * height)
        self.time = time
        self.width = width
        self.height = height
        self.brightness = brightness
        self.barcodes = barcodes
        self.exposure = exposure
        self.isSettled = isSettled
    }

    /// Turned clockwise by a multiple of 90 degrees: camera sensors lie on
    /// their side when the phone is upright.
    public func rotated(by degrees: Int) -> LuaCameraFrame {
        let turns = ((degrees / 90) % 4 + 4) % 4
        guard turns > 0 else { return self }
        var result = self
        for _ in 0..<turns { result = result.turned() }
        return result
    }

    private func turned() -> LuaCameraFrame {
        var turned = [UInt8]()
        turned.reserveCapacity(brightness.count)
        for y in 0..<width {
            for x in 0..<height { turned.append(brightness[(height - 1 - x) * width + y]) }
        }
        let codes = barcodes.map { LuaBarcode(text: $0.text, kind: $0.kind, x: 1 - $0.y, y: $0.x) }
        return LuaCameraFrame(time: time, width: height, height: width, brightness: turned, barcodes: codes,
                              exposure: exposure, isSettled: isSettled)
    }
}

/// The distances to what a depth sensor sees.
public struct LuaDepthMap: Sendable, Equatable {
    public var width: Int
    public var height: Int
    /// In meters, row by row from the top left; 0 where it is not known.
    public var distances: [Float]
    /// The focal length of the lens, in pixels of this map.
    public var focalLength: Double
    /// The pixel that the lens looks straight at.
    public var centerX: Double
    public var centerY: Double

    /// The lens looks at the middle when nothing else is given.
    public init(width: Int, height: Int, distances: [Float], focalLength: Double, centerX: Double? = nil,
                centerY: Double? = nil) {
        precondition(distances.count == width * height)
        self.width = width
        self.height = height
        self.distances = distances
        self.focalLength = focalLength
        self.centerX = centerX ?? Double(width - 1) / 2
        self.centerY = centerY ?? Double(height - 1) / 2
    }

    /// Turned clockwise by a multiple of 90 degrees.
    public func rotated(by degrees: Int) -> LuaDepthMap {
        let turns = ((degrees / 90) % 4 + 4) % 4
        return (0..<turns).reduce(self) { map, _ in map.turned() }
    }

    private func turned() -> LuaDepthMap {
        var turned = [Float]()
        turned.reserveCapacity(distances.count)
        for y in 0..<width {
            for x in 0..<height { turned.append(distances[(height - 1 - x) * width + y]) }
        }
        return LuaDepthMap(width: height, height: width, distances: turned, focalLength: focalLength,
                           centerX: Double(height - 1) - centerY, centerY: centerX)
    }

    func cropped(to area: LuaCameraArea) -> LuaDepthMap {
        guard area != .all else { return self }
        let columns = LuaCameraArea.cells(area.x, area.width, of: width)
        let rows = LuaCameraArea.cells(area.y, area.height, of: height)
        var part = [Float]()
        part.reserveCapacity(columns.count * rows.count)
        for y in rows { part += distances[(y * width + columns.lowerBound)..<(y * width + columns.upperBound)] }
        return LuaDepthMap(width: columns.count, height: rows.count, distances: part, focalLength: focalLength,
                           centerX: centerX - Double(columns.lowerBound), centerY: centerY - Double(rows.lowerBound))
    }
}

/// Adds up the frames of a depth sensor, whose noise goes down with the
/// average. For one thread at a time.
public final class LuaDepthSum: @unchecked Sendable {
    public let width: Int
    public let height: Int
    public private(set) var frames = 0
    private let sum: OpaquePointer

    public init?(width: Int, height: Int) {
        guard width > 0, height > 0, let sum = luart_depth_sum_new(Int32(width), Int32(height)) else { return nil }
        self.width = width
        self.height = height
        self.sum = sum
    }

    deinit { luart_depth_sum_free(sum) }

    /// Rows of 32-bit floats, in meters.
    public func add(_ rows: UnsafeRawPointer, bytesPerRow: Int) {
        luart_depth_sum_add(sum, rows, bytesPerRow)
        frames += 1
    }

    /// In meters; 0 for places that most frames miss.
    public var average: [Float] {
        [Float](unsafeUninitializedCapacity: width * height) { buffer, count in
            luart_depth_sum_average(sum, buffer.baseAddress!)
            count = width * height
        }
    }
}

/// How bright each pixel of a photo is, from 0 to 1, in proportion to the
/// light.
public struct LuaPhotoLight: Sendable, Equatable {
    public var width: Int
    public var height: Int
    public var values: [Float]

    public init(width: Int, height: Int, values: [Float]) {
        precondition(values.count == width * height)
        self.width = width
        self.height = height
        self.values = values
    }
}

/// The phone's camera.
public protocol LuaCameraSource: Sendable {
    /// Asks the user for permission, if they have not been asked; returns
    /// whether it is allowed.
    func authorize() async -> Bool
    /// Takes these settings, now if the camera is on and otherwise for when
    /// it is. Throws, and changes nothing, when it does not have them.
    func use(_ settings: LuaCameraSettings) throws
    /// Switches the camera on and sends about ten frames a second to
    /// `handler`, on any thread, until `stop`.
    func start(handler: @escaping @Sendable (LuaCameraFrame) -> Void) throws
    /// Switches the camera off, finishing a video that is being recorded.
    func stop()
    /// The next picture that the camera sees, for looking at; it must be on.
    /// `settled` waits until focus and exposure have adapted, if the camera
    /// has only just come on. Throws when no picture comes.
    func nextPicture(settled: Bool) async throws -> LuaPicture
    /// Takes a photo, once the picture has settled if the camera has only
    /// just come on. The name's extension says which kind.
    func takePhoto(to url: URL) async throws
    /// Records to a new file; returns once that has started. What has been
    /// recorded must not be lost when the app ends. `onEnd` is called, on a
    /// thread of its own, when the recording ends without `stopRecording`, as
    /// when the camera is switched off; without an error, the file is complete.
    func startRecording(to url: URL, withSound: Bool, onEnd: @escaping @Sendable (Error?) -> Void) async throws
    /// Finishes the file.
    func stopRecording() async throws
    /// Adds a copy of a photo or video to the photo library.
    func saveToPhotos(_ url: URL) async throws
    /// Measures distances with the Face ID camera (front) or the LiDAR
    /// scanner (back), as the average of so many frames, upright and not
    /// mirrored. The camera need not be on; if it is, it may pause meanwhile.
    func measureDepth(_ position: LuaCameraSettings.Position, frames: Int) async throws -> LuaDepthMap
    /// Reads the part of a photo that `area` holds, in fractions of it, the
    /// right way up and with a longer side of at most `size` pixels.
    func readPhoto(_ url: URL, area: LuaPictureBox, size: Int) throws -> LuaPhotoLight
}

extension LuaCameraSource {
    public func readPhoto(_ url: URL, area: LuaPictureBox, size: Int) throws -> LuaPhotoLight {
        try LuaPhotoLight(contentsOf: url, area: area, size: size)
    }
}

/// What the `camera` library of one run needs; part of a `LuaSensing`.
final class CameraService: @unchecked Sendable {
    private struct Listener {
        enum Kind {
            case movement(MovementDetector)
            case barcode(BarcodeTracker, text: String?, area: LuaCameraArea)
            /// `wait_for`, whose calls share `waited`.
            case nextBarcode(gap: Double, text: String?, area: LuaCameraArea)
            case brightness(BrightnessMeter)
            /// It gets bright or dark.
            case light(LightDetector)
        }
        var kind: Kind
        var deliver: ([String: Any]) -> Void
    }

    private let source: any LuaCameraSource
    private let microphone: (any LuaMicrophone)?
    private let started: TimeInterval
    private let recorder: LuaRecorder
    /// Sends an event for a listener.
    private let send: @Sendable (Int, [String: Any]) -> Void

    /// Guards the listeners. Never held while calling out.
    private let lock = NSLock()
    private var listeners: [Int: Listener] = [:]
    /// The codes that `wait_for` has returned and that are still in view, so
    /// that a script that waits in a loop gets each one once.
    private var waited = BarcodeTracker(gap: BarcodeTracker.standardGap)
    private var nextID = -1
    /// Photos being taken. The flash is not movement.
    private var photos = 0

    /// Makes switching the camera on and off happen in order.
    private let control = NSRecursiveLock()
    // Guarded by `control`.
    private var settings = LuaCameraSettings()
    /// Who needs the camera on: listeners, photos, live views and videos.
    private var users: Set<Int> = []
    private var isOn = false
    private var uses = 0
    /// The user that is the video being recorded.
    private var recording: Int?
    /// Counts `stop`s, so that what was starting then does not go on.
    private var generation = 0

    /// How long the camera stays on when nothing uses it, so that a script
    /// that takes photos in a loop does not wait for it each time.
    private static let linger: TimeInterval = 3

    init(source: any LuaCameraSource, microphone: (any LuaMicrophone)?, recordings: LuaRecordings,
         started: TimeInterval,
         send: @escaping @Sendable (Int, [String: Any]) -> Void) {
        self.source = source
        self.microphone = microphone
        self.started = started
        recorder = LuaRecorder(files: recordings)
        self.send = send
    }

    var isListening: Bool { lock.withLock { listeners.keys.contains { $0 > 0 } } }

    /// Stops everything: the script has ended.
    func stop() {
        control.lock()
        defer { control.unlock() }
        generation += 1
        lock.withLock {
            listeners.removeAll()
            waited = BarcodeTracker(gap: BarcodeTracker.standardGap)
        }
        users.removeAll()
        recording = nil
        uses += 1
        if isOn {
            isOn = false
            source.stop()
        }
        if settings != LuaCameraSettings() {
            settings = LuaCameraSettings()
            try? source.use(settings)
        }
    }

    // MARK: On and off

    private func newID() -> Int {
        lock.withLock {
            nextID -= 1
            return nextID
        }
    }

    private func acquire(_ user: Int) throws {
        control.lock()
        defer { control.unlock() }
        uses += 1
        if !isOn {
            // Other scripts may have left theirs.
            try source.use(settings)
            try source.start { [weak self] in self?.receive($0) }
            isOn = true
        }
        users.insert(user)
    }

    private func release(_ user: Int) {
        control.lock()
        defer { control.unlock() }
        guard users.remove(user) != nil, users.isEmpty else { return }
        let uses = uses
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.linger) { [weak self] in
            guard let self else { return }
            control.lock()
            defer { control.unlock() }
            guard self.uses == uses, isOn else { return }
            isOn = false
            source.stop()
        }
    }

    // MARK: Live view

    /// Switches the camera on for a view that shows its picture. Returns
    /// what to give to `closePreview`.
    func openPreview() async throws -> Int {
        guard await source.authorize() else { throw Self.notAllowed }
        let id = newID()
        // Starting takes a moment, which would hold up other tasks.
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try self.acquire(id) })
            }
        }
        return id
    }

    func closePreview(_ id: Int) { release(id) }

    /// What the camera sees now, for the `vision` library, which keeps it on
    /// with `openPreview`.
    func nextPicture(settled: Bool) async throws -> LuaPicture { try await source.nextPicture(settled: settled) }

    // MARK: What the camera sees

    private func receive(_ frame: LuaCameraFrame) {
        var deliveries: [() -> Void] = []
        lock.withLock {
            let time = Self.rounded(frame.time - started)
            waited.update(frame)
            for (id, var listener) in listeners {
                let deliver = listener.deliver
                switch listener.kind {
                case .movement(var detector):
                    guard photos == 0 else { continue }
                    if let movement = detector.process(frame) {
                        let event = ["time": time, "amount": Self.rounded(movement.amount),
                                     "x": Self.rounded(movement.x), "y": Self.rounded(movement.y)]
                        deliveries.append { deliver(event) }
                    }
                    listener.kind = .movement(detector)
                case .barcode(var tracker, let text, let area):
                    tracker.update(frame)
                    for code in frame.barcodes where Self.matches(code, text, area) && tracker.take(code) {
                        let event = Self.event(code, time: time)
                        deliveries.append { deliver(event) }
                    }
                    listener.kind = .barcode(tracker, text: text, area: area)
                case .nextBarcode(let gap, let text, let area):
                    waited.gap = gap
                    if let code = frame.barcodes.first(where: { Self.matches($0, text, area) && waited.take($0) }) {
                        let event = Self.event(code, time: time)
                        deliveries.append { deliver(event) }
                        listeners[id] = nil  // it wants only one
                        continue
                    }
                case .brightness(var meter):
                    // The flash is not what the script asks about.
                    guard photos == 0 else { continue }
                    if let lux = meter.process(frame) {
                        let event = ["time": time, "brightness": lux]
                        deliveries.append { deliver(event) }
                    }
                    listener.kind = .brightness(meter)
                case .light(var detector):
                    guard photos == 0 else { continue }
                    if let lux = detector.process(frame) {
                        let event = ["time": time, "brightness": lux]
                        deliveries.append { deliver(event) }
                    }
                    listener.kind = .light(detector)
                }
                listeners[id] = listener
            }
        }
        deliveries.forEach { $0() }
    }

    private static func matches(_ code: LuaBarcode, _ text: String?, _ area: LuaCameraArea) -> Bool {
        (text == nil || text == code.text) && area.contains(code.x, code.y)
    }

    private static func event(_ code: LuaBarcode, time: Double) -> [String: Any] {
        ["time": time, "text": code.text, "type": code.kind, "x": rounded(code.x), "y": rounded(code.y)]
    }

    private static func rounded(_ value: Double) -> Double {
        value.isFinite ? (value * 10_000).rounded() / 10_000 : 0
    }

    /// The picture is about to change, or has just changed, because of the
    /// camera itself.
    private func forEachMovement(_ change: (inout MovementDetector) -> Void) {
        lock.withLock {
            for (id, listener) in listeners {
                guard case .movement(var detector) = listener.kind else { continue }
                change(&detector)
                listeners[id]?.kind = .movement(detector)
            }
        }
    }

    private func add(_ id: Int, _ kind: Listener.Kind, deliver: @escaping ([String: Any]) -> Void) throws {
        try acquire(id)
        lock.withLock { listeners[id] = Listener(kind: kind, deliver: deliver) }
    }

    private func remove(_ id: Int) {
        lock.withLock { listeners[id] = nil }
        release(id)
    }

    // MARK: Requests

    private static let notAllowed =
        LuaServiceError("this app may not use the camera; allow it in Settings, under Privacy & Security", .permissionDenied)

    func handle(_ call: String, _ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        let source = source
        func number(_ name: String) -> Double? { HostBridge.number(request[name]) }
        let id = Int(number("id") ?? 0)
        let name = request["name"] as? String ?? ""
        let url = URL(fileURLWithPath: request["path"] as? String ?? "")
        func authorize() throws {
            guard try HostBridge.wait(keepGoing: keepGoing, { await source.authorize() }) else {
                throw Self.notAllowed
            }
        }

        switch call {
        case "authorize":
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { await source.authorize() })
        case "new_name":
            let isVideo = request["kind"] as? String == "video"
            return Answer(value: Self.newName(isVideo ? "Video" : "Photo", isVideo ? "mov" : "jpg",
                                              in: URL(fileURLWithPath: request["folder"] as? String ?? "")))
        case "take_photo":
            guard ["jpg", "jpeg", "heic"].contains(url.pathExtension.lowercased()) else {
                return .failure("\(name): the name must end in .jpg or .heic")
            }
            try authorize()
            let user = newID()
            // On during the delay too, so that the picture has settled.
            try acquire(user)
            defer { release(user) }
            if let delay = number("delay"), delay > 0 {
                try Inbox { _ in false }.wait(atMost: delay, keepGoing: keepGoing)
            }
            lock.withLock { photos += 1 }
            defer {
                lock.withLock { photos -= 1 }
                forEachMovement { $0.skip(0.5) }
            }
            try HostBridge.wait(keepGoing: keepGoing) { try await source.takePhoto(to: url) }
            return Answer(value: name)
        case "record":
            let run = try startRecording(url, name, request, authorize, keepGoing)
            do {
                try Inbox { _ in false }.wait(atMost: number("seconds") ?? 10, keepGoing: keepGoing)
            } catch {
                // The script has been stopped, which its owner also tells
                // us; finish the file without waiting.
                if let draft = recorder.draft {
                    Task { [self] in
                        _ = await finish(draft)
                        endRecording(run)
                    }
                }
                throw error
            }
            return try stopRecording(keepGoing)
        case "start_recording":
            _ = try startRecording(url, name, request, authorize, keepGoing)
            return Answer(value: name)
        case "recording":
            return Answer(value: recorder.state)
        case "stop_recording":
            return try stopRecording(keepGoing)
        case "save_to_photos":
            guard FileManager.default.fileExists(atPath: url.path) else { return .failure("\(name): no such file", .notFound) }
            guard ["jpg", "jpeg", "heic", "png", "mov", "mp4"].contains(url.pathExtension.lowercased()) else {
                return .failure("\(name): not a photo or a video", .invalidData)
            }
            try HostBridge.wait(keepGoing: keepGoing) { try await source.saveToPhotos(url) }
            return Answer()
        case "set":
            try change(request)
            return Answer()
        case "depth":
            try authorize()
            if let delay = number("delay"), delay > 0 {
                try Inbox { _ in false }.wait(atMost: delay, keepGoing: keepGoing)
            }
            guard control.withLock({ recording == nil }) else {
                return .failure("distances cannot be measured while recording a video", .busy)
            }
            let position = (request["camera"] as? String).flatMap(LuaCameraSettings.Position.init)
                ?? control.withLock { settings.position }
            let frames = Int(number("frames") ?? 30)
            // The picture stops meanwhile, which is not movement.
            lock.withLock { photos += 1 }
            defer {
                lock.withLock { photos -= 1 }
                forEachMovement { $0.restart() }
            }
            let map = try HostBridge.wait(keepGoing: keepGoing) {
                try await source.measureDepth(position, frames: frames)
            }.cropped(to: LuaCameraArea(request["area"]))
            guard map.width > 1, map.height > 1 else { return .failure("the area is too small", .failed) }
            return Answer(value: ["width": map.width, "height": map.height, "focal": map.focalLength,
                                  "x": map.centerX, "y": map.centerY],
                          payload: map.distances.withUnsafeBytes { Data($0) })
        case "read_photo":
            guard FileManager.default.fileExists(atPath: url.path) else { return .failure("\(name): no such file", .notFound) }
            let area = LuaCameraArea(request["area"])
            let box = LuaPictureBox(left: area.x, top: area.y, width: area.width, height: area.height)
            let size = Int(number("size") ?? 1024)
            do {
                let light = try source.readPhoto(url, area: box, size: size)
                guard light.width > 1, light.height > 1 else { return .failure("the area is too small", .failed) }
                return Answer(value: ["width": light.width, "height": light.height],
                              payload: light.values.withUnsafeBytes { Data($0) })
            } catch let error as LuaServiceError {
                return .failure("\(name): \(error.message)", error.code)
            }
        case "brightness":
            try authorize()
            let inbox = Inbox { !$0.isEmpty }
            let waiter = newID()
            // Half a second evens out lamps that flicker.
            try add(waiter, .brightness(BrightnessMeter(area: LuaCameraArea(request["area"]), interval: 0.5)),
                    deliver: inbox.add)
            defer { remove(waiter) }
            try inbox.wait(atMost: 8, keepGoing: keepGoing)
            guard let lux = inbox.all.first?["brightness"] else {
                return .failure("the camera gave no picture to measure", .unavailable)
            }
            return Answer(value: lux)
        case "watch_brightness":
            try authorize()
            let meter = BrightnessMeter(area: LuaCameraArea(request["area"]), interval: 1 / (number("rate") ?? 5))
            let send = send
            try add(id, .brightness(meter)) { send(id, $0) }
            if !keepGoing() { remove(id) }
            return Answer()
        case "on", "wait":
            let waits = call == "wait"
            let kind = try trigger(request, waits: waits)
            try authorize()
            guard waits else {
                let send = send
                try add(id, kind) { send(id, $0) }
                // Stopped meanwhile: nobody would switch the camera off.
                if !keepGoing() { remove(id) }
                return Answer()
            }
            let inbox = Inbox { !$0.isEmpty }
            let waiter = newID()
            try add(waiter, kind, deliver: inbox.add)
            defer { remove(waiter) }
            try inbox.wait(atMost: number("timeout"), keepGoing: keepGoing)
            return Answer(value: inbox.all.first)
        case "stop":
            remove(id)
            return Answer()
        default:
            return .failure("unknown camera call '\(call)'")
        }
    }

    private func trigger(_ request: [String: Any], waits: Bool) throws -> Listener.Kind {
        func number(_ name: String, in fields: [String: Any]) -> Double? { HostBridge.number(fields[name]) }
        let area = LuaCameraArea(request["area"])
        let gap = number("gap", in: request) ?? BarcodeTracker.standardGap
        switch request["trigger"] as? String {
        case "movement":
            return .movement(MovementDetector(sensitivity: number("sensitivity", in: request) ?? 0.5, area: area,
                                              gap: gap))
        case "barcode":
            let text = request["text"] as? String
            return waits ? .nextBarcode(gap: gap, text: text, area: area)
                : .barcode(BarcodeTracker(gap: gap), text: text, area: area)
        case "bright":
            return .light(LightDetector(.bright, level: number("level", in: request) ?? 100, area: area))
        case "dark":
            return .light(LightDetector(.dark, level: number("level", in: request) ?? 10, area: area))
        default:
            throw LuaServiceError("there is no camera trigger '\(request["trigger"] as? String ?? "")'")
        }
    }

    private func change(_ request: [String: Any]) throws {
        control.lock()
        defer { control.unlock() }
        var new = settings
        /// `nil` for "auto".
        func number(_ name: String, _ old: Double?) -> Double? {
            guard let value = request[name] else { return old }
            return value is String ? nil : HostBridge.number(value)
        }
        if let position = (request["camera"] as? String).flatMap(LuaCameraSettings.Position.init) {
            if position != new.position {
                // What suits one camera is not what suits the other.
                let flash = new.flash
                new = LuaCameraSettings()
                new.flash = flash
            }
            new.position = position
        }
        if let flash = (request["flash"] as? String).flatMap(LuaCameraSettings.Flash.init) { new.flash = flash }
        new.zoom = number("zoom", new.zoom) ?? 1
        new.torch = number("torch", new.torch) ?? 0
        new.exposure = number("exposure", new.exposure) ?? 0
        if let point = request["focus"] as? [String: Any], let x = HostBridge.number(point["x"]),
           let y = HostBridge.number(point["y"]) {
            new.focus = nil
            new.focusPoint = LuaPicturePoint(x: x, y: y)
        } else if request["focus"] != nil {
            new.focus = number("focus", new.focus)
            new.focusPoint = nil
        }
        new.shutter = number("shutter", new.shutter)
        new.iso = number("iso", new.iso)
        new.whiteBalance = number("white_balance", new.whiteBalance)
        guard new != settings else { return }
        if recording != nil, new.position != settings.position || new.isManual != settings.isManual {
            throw LuaServiceError("this cannot be changed while recording", .busy)
        }
        try source.use(new)
        settings = new
        forEachMovement { $0.restart() }
    }

    // MARK: Videos

    /// Returns the camera's user for this video.
    private func startRecording(_ url: URL, _ name: String, _ request: [String: Any], _ authorize: () throws -> Void,
                                _ keepGoing: () -> Bool) throws -> Int {
        guard url.pathExtension.lowercased() == "mov" else {
            throw LuaServiceError("\(name): the name must end in .mov")
        }
        let withSound = request["sound"] as? Bool ?? true
        try authorize()
        if withSound {
            let microphone = microphone
            guard try HostBridge.wait(keepGoing: keepGoing, { await microphone?.authorize() ?? false }) else {
                throw LuaServiceError("this app may not use the microphone; allow it in Settings, under "
                    + "Privacy & Security, or record with sound = false", .permissionDenied)
            }
        }
        let user = newID()
        let (draft, generation) = try control.withLock {
            let draft = try recorder.begin(url, name: name, overwrites: request["overwrite"] as? Bool ?? false)
            do {
                try acquire(user)
            } catch {
                recorder.abandon(draft)
                throw error
            }
            recording = user
            return (draft, self.generation)
        }
        do {
            let source = source
            // The file is finished even if this object is gone.
            let onEnd: @Sendable (Error?) -> Void = { [recorder, weak self] error in
                if recorder.end(draft, error: error, byItself: true) != nil { self?.endRecording(user) }
            }
            try HostBridge.wait(keepGoing: keepGoing) {
                try await source.startRecording(to: draft.file, withSound: withSound, onEnd: onEnd)
            }
        } catch is Stopped {
            // It may start yet, and is finished by the source's `stop` then.
            endRecording(user)
            throw Stopped()
        } catch {
            recorder.abandon(draft)
            endRecording(user)
            throw error
        }
        guard control.withLock({ self.generation == generation }) else { throw Stopped() }
        // Videos show less of the scene than photos.
        forEachMovement { $0.restart() }
        return user
    }

    private func endRecording(_ user: Int) {
        control.withLock { if recording == user { recording = nil } }
        release(user)
        forEachMovement { $0.restart() }
    }

    private func stopRecording(_ keepGoing: () -> Bool) throws -> Answer {
        guard let user = control.withLock({ recording }), let draft = recorder.draft else {
            return try recorder.answer(nil)
        }
        defer { endRecording(user) }
        return try recorder.answer(HostBridge.wait(keepGoing: keepGoing) { [self] in await finish(draft) })
    }

    /// Finishes the video's file.
    private func finish(_ draft: LuaRecordings.Draft) async -> Result<String, LuaServiceError>? {
        do {
            try await source.stopRecording()
            return recorder.end(draft)
        } catch {
            return recorder.end(draft, error: error)
        }
    }

    /// A name that no file in the folder has, such as
    /// `Photo 2026-12-26 at 14.05.09.jpg`.
    static func newName(_ kind: String, _ ending: String, in folder: URL, at date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "\(kind) \(formatter.string(from: date))"
        var name = "\(base).\(ending)"
        var count = 1
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) {
            count += 1
            name = "\(base) \(count).\(ending)"
        }
        return name
    }
}
