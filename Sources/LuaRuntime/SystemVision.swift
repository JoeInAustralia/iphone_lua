import Foundation

/// Looks at pictures with the system's Vision framework, where there is one
/// (not on Linux). Everything happens on the device.
public enum LuaSystemVision {
    public static var reader: (any LuaPictureReader)? {
        #if canImport(Vision) && canImport(ImageIO)
        return SystemPictureReader.shared
        #else
        return nil
        #endif
    }

    #if canImport(Vision) && canImport(ImageIO)
    /// A reader that reads text as on iOS 27, for the tests.
    static var readerForNewerSystems: any LuaPictureReader { SystemPictureReader(avoidsNewestText: true) }
    #endif
}

#if canImport(Vision) && canImport(ImageIO)
import CoreGraphics
import CoreML
import ImageIO
import Vision

private final class SystemPictureReader: LuaPictureReader {
    static let shared: SystemPictureReader = {
        if #available(iOS 27, macOS 27, *) { return SystemPictureReader(avoidsNewestText: true) }
        return SystemPictureReader(avoidsNewestText: false)
    }()

    /// Vision's newest way to read text finds little or nothing in iOS 27 and
    /// macOS 27, without an error, after half a minute of getting ready. The
    /// one before it and the quick one still work.
    private let avoidsNewestText: Bool

    init(avoidsNewestText: Bool) { self.avoidsNewestText = avoidsNewestText }

    /// One thing at a time: Vision can come to a standstill when several
    /// requests run at once.
    private let queue = DispatchQueue(label: "LuaRuntime.vision", qos: .userInitiated)

    private func run<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try autoreleasepool(invoking: work) }) }
        }
    }

    func names() async throws -> [String] {
        try await run { try VNClassifyImageRequest().supportedIdentifiers().map(VisionService.plainName).sorted() }
    }

    func languages() async throws -> [String] {
        try await run { try Self.textRequest(.newest).supportedRecognitionLanguages() }
    }

    func look(for sight: LuaSight, in picture: LuaPicture, options: LuaSightOptions) async throws -> [LuaSeen] {
        try await run { [avoidsNewestText] in
            let picture = try Upright(picture)
            switch sight {
            case .text: return try Self.text(picture, options, avoidsNewest: avoidsNewestText)
            case .classify: return try Self.classify(picture)
            case .faces: return try Self.faces(picture)
            case .animals: return try Self.animals(picture)
            case .bodies: return try Self.bodies(picture)
            case .hands: return try Self.hands(picture)
            }
        }
    }

    // MARK: Pictures

    /// A picture that Vision can take, with how it must be turned.
    private struct Upright {
        let handler: () -> VNImageRequestHandler
        /// Width divided by height, once upright.
        let aspect: Double

        init(_ picture: LuaPicture) throws {
            switch picture {
            case .file(let url):
                self.init(try Self.load(CGImageSourceCreateWithURL(url as CFURL, nil), url.lastPathComponent))
            case .data(let data):
                self.init(try Self.load(CGImageSourceCreateWithData(data as CFData, nil), "the picture"))
            case .image(let image):
                self.init(image)
            case .pixels(let buffer, let rotation):
                let turns = ((rotation / 90) % 4 + 4) % 4
                let orientation: CGImagePropertyOrientation = [.up, .right, .down, .left][turns]
                let width = Double(CVPixelBufferGetWidth(buffer)), height = Double(CVPixelBufferGetHeight(buffer))
                self.init(aspect: turns % 2 == 0 ? width / height : height / width) {
                    VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:])
                }
            }
        }

        private init(_ image: CGImage) {
            self.init(aspect: Double(image.width) / Double(max(image.height, 1))) {
                VNImageRequestHandler(cgImage: image, options: [:])
            }
        }

        private init(aspect: Double, handler: @escaping () -> VNImageRequestHandler) {
            self.aspect = aspect
            self.handler = handler
        }

        /// Turns the picture as its file says, and makes very large ones
        /// smaller, which would take much memory.
        private static func load(_ source: CGImageSource?, _ name: String) throws -> CGImage {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4096,
            ]
            guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                throw LuaServiceError("\(name): not a picture")
            }
            return image
        }
    }

    // MARK: Requests

    private static func perform<Request: VNRequest>(_ picture: Upright, _ make: () throws -> Request) throws -> Request {
        do {
            let request = try make()
            try picture.handler().perform([request])
            return request
        } catch let error as LuaServiceError {
            throw error
        } catch {
            // iOS may refuse the graphics chip to an app in the background, and
            // the Simulator has no neural engine.
            return try performOnProcessor(picture, make)
        }
    }

    private static func performOnProcessor<Request: VNRequest>(_ picture: Upright,
                                                              _ make: () throws -> Request) throws -> Request {
        let request = try make()
        for device in MLComputeDevice.allComputeDevices {
            if case .cpu = device { request.setComputeDevice(device, for: .main) }
        }
        do {
            try picture.handler().perform([request])
        } catch {
            throw LuaServiceError("the picture cannot be looked at now: \(error.localizedDescription)")
        }
        return request
    }

    private static func point(_ point: CGPoint) -> LuaPicturePoint {
        // Vision counts from the bottom.
        LuaPicturePoint(x: point.x, y: 1 - point.y)
    }

    private static func box(_ rect: CGRect) -> LuaPictureBox {
        LuaPictureBox(left: rect.minX, top: 1 - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Vision's ways to read text.
    private enum TextReading { case newest, older, quick }

    private static func textRequest(_ reading: TextReading) -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = reading == .quick ? .fast : .accurate
        if reading == .older { request.revision = VNRecognizeTextRequestRevision2 }
        return request
    }

    /// The supported languages that these mean, or `nil` when one is missing.
    private static func languages(_ wanted: [String], for request: VNRecognizeTextRequest) throws -> [String]? {
        let supported = try request.supportedRecognitionLanguages()
        var found: [String] = []
        for language in wanted {
            let name = language.lowercased().replacingOccurrences(of: "_", with: "-")
            guard let match = supported.first(where: { $0.lowercased() == name })
                ?? supported.first(where: { $0.lowercased().hasPrefix(name + "-") }) else { return nil }
            found.append(match)
        }
        return found
    }

    private static func text(_ picture: Upright, _ options: LuaSightOptions, avoidsNewest: Bool) throws -> [LuaSeen] {
        if options.isFast { return try text(picture, options.languages, .quick) }
        guard avoidsNewest else { return try text(picture, options.languages, .newest) }
        if try canReadOlder(options.languages), let found = try? text(picture, options.languages, .older),
           !found.isEmpty {
            return found
        }
        // The quick way reads fewer languages.
        if options.languages.isEmpty || (try languages(options.languages, for: textRequest(.quick))) != nil {
            return try text(picture, options.languages, .quick)
        }
        return try text(picture, options.languages, .newest)
    }

    private static func canReadOlder(_ wanted: [String]) throws -> Bool {
        guard VNRecognizeTextRequest.supportedRevisions.contains(VNRecognizeTextRequestRevision2) else { return false }
        return try languages(wanted, for: textRequest(.older)) != nil
    }

    private static func text(_ picture: Upright, _ wanted: [String], _ reading: TextReading) throws -> [LuaSeen] {
        let request = try perform(picture) { () -> VNRecognizeTextRequest in
            let request = textRequest(reading)
            if wanted.isEmpty {
                if reading == .older {
                    // It cannot find out the language, so it gets those of the
                    // phone and the others with the same letters.
                    let phone = Locale.preferredLanguages.compactMap { try? languages([$0], for: request)?.first }
                    let latin = try ["en", "fr", "it", "de", "es", "pt"].compactMap {
                        try languages([$0], for: request)?.first
                    }
                    var seen = Set<String>()
                    request.recognitionLanguages = (phone + latin).filter { seen.insert($0).inserted }
                } else {
                    request.automaticallyDetectsLanguage = true
                }
                return request
            }
            guard let found = try languages(wanted, for: request) else {
                let missing = try wanted.first { try languages([$0], for: request) == nil } ?? ""
                throw LuaServiceError("the language '\(missing)' cannot be read"
                    + (reading == .quick ? " with fast = true" : "") + "; vision.languages lists those that can")
            }
            request.recognitionLanguages = found
            return request
        }
        return (request.results ?? []).compactMap { line in
            line.topCandidates(1).first.map {
                LuaSeen(confidence: Double($0.confidence), box: box(line.boundingBox), text: $0.string)
            }
        }
    }

    private static func classify(_ picture: Upright) throws -> [LuaSeen] {
        let request = try perform(picture) { VNClassifyImageRequest() }
        return (request.results ?? []).filter { $0.confidence >= 0.01 }
            .sorted { $0.confidence > $1.confidence }
            .map { LuaSeen(confidence: Double($0.confidence), name: VisionService.plainName($0.identifier)) }
    }

    private static func faces(_ picture: Upright) throws -> [LuaSeen] {
        let found = try perform(picture) { VNDetectFaceRectanglesRequest() }.results ?? []
        guard !found.isEmpty else { return [] }
        let detailed = try perform(picture) { () -> VNDetectFaceLandmarksRequest in
            let request = VNDetectFaceLandmarksRequest()
            request.inputFaceObservations = found
            return request
        }.results ?? []
        func centre(_ region: VNFaceLandmarkRegion2D?) -> LuaPicturePoint? {
            guard let points = region?.pointsInImage(imageSize: CGSize(width: 1, height: 1)), !points.isEmpty else {
                return nil
            }
            let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
            return point(CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count)))
        }
        func degrees(_ angle: NSNumber?) -> Double { (angle?.doubleValue ?? 0) * 180 / .pi }
        return found.enumerated().map { index, face in
            let marks = (detailed.first { $0.uuid == face.uuid }
                ?? (detailed.count == found.count ? detailed[index] : nil))?.landmarks
            var points: [String: LuaPicturePoint] = [:]
            points["nose"] = centre(marks?.nose)
            points["mouth"] = centre(marks?.outerLips)
            return LuaSeen(confidence: Double(face.confidence), box: box(face.boundingBox), points: points,
                           eyes: [marks?.leftEye, marks?.rightEye].compactMap(centre).sorted { $0.x < $1.x },
                           head: LuaSeen.Head(roll: degrees(face.roll), yaw: degrees(face.yaw),
                                              pitch: degrees(face.pitch)))
        }
    }

    private static func animals(_ picture: Upright) throws -> [LuaSeen] {
        let request = try perform(picture) { VNRecognizeAnimalsRequest() }
        return (request.results ?? []).compactMap { animal in
            animal.labels.first.map {
                LuaSeen(confidence: Double($0.confidence), box: box(animal.boundingBox),
                        name: VisionService.plainName($0.identifier))
            }
        }
    }

    /// Less certain joints are often in the wrong place.
    private static let leastJointConfidence: Float = 0.3

    private static let bodyJoints: [(VNHumanBodyPoseObservation.JointName, String)] = [
        (.nose, "nose"), (.leftEye, "left_eye"), (.rightEye, "right_eye"), (.leftEar, "left_ear"),
        (.rightEar, "right_ear"), (.neck, "neck"), (.leftShoulder, "left_shoulder"),
        (.rightShoulder, "right_shoulder"), (.leftElbow, "left_elbow"), (.rightElbow, "right_elbow"),
        (.leftWrist, "left_wrist"), (.rightWrist, "right_wrist"), (.root, "hips"), (.leftHip, "left_hip"),
        (.rightHip, "right_hip"), (.leftKnee, "left_knee"), (.rightKnee, "right_knee"),
        (.leftAnkle, "left_ankle"), (.rightAnkle, "right_ankle"),
    ]

    private static func bodies(_ picture: Upright) throws -> [LuaSeen] {
        let request = try perform(picture) { VNDetectHumanBodyPoseRequest() }
        return try (request.results ?? []).compactMap { body in
            let found = try body.recognizedPoints(.all)
            var points: [String: LuaPicturePoint] = [:]
            for (joint, name) in bodyJoints {
                if let place = found[joint], place.confidence >= leastJointConfidence {
                    points[name] = point(place.location)
                }
            }
            guard let box = LuaPictureBox(around: points.values) else { return nil }
            return LuaSeen(confidence: Double(body.confidence), box: box, points: points)
        }
    }

    private static let handJoints: [(VNHumanHandPoseObservation.JointName, String)] = [
        (.wrist, "wrist"),
        (.thumbCMC, "thumb_base"), (.thumbMP, "thumb_lower"), (.thumbIP, "thumb_upper"), (.thumbTip, "thumb_tip"),
        (.indexMCP, "index_base"), (.indexPIP, "index_lower"), (.indexDIP, "index_upper"), (.indexTip, "index_tip"),
        (.middleMCP, "middle_base"), (.middlePIP, "middle_lower"), (.middleDIP, "middle_upper"),
        (.middleTip, "middle_tip"),
        (.ringMCP, "ring_base"), (.ringPIP, "ring_lower"), (.ringDIP, "ring_upper"), (.ringTip, "ring_tip"),
        (.littleMCP, "little_base"), (.littlePIP, "little_lower"), (.littleDIP, "little_upper"),
        (.littleTip, "little_tip"),
    ]

    private static func hands(_ picture: Upright) throws -> [LuaSeen] {
        let request = try perform(picture) { () -> VNDetectHumanHandPoseRequest in
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 6
            return request
        }
        return try (request.results ?? []).compactMap { hand in
            let found = try hand.recognizedPoints(.all)
            var points: [String: LuaPicturePoint] = [:]
            for (joint, name) in handJoints {
                if let place = found[joint], place.confidence >= leastJointConfidence {
                    points[name] = point(place.location)
                }
            }
            guard let box = LuaPictureBox(around: points.values) else { return nil }
            let side: String? = switch hand.chirality {
            case .left: "left"
            case .right: "right"
            default: nil
            }
            return LuaSeen(confidence: Double(hand.confidence), box: box, points: points, side: side,
                           fingers: LuaHand.stretchedFingers(points, aspect: picture.aspect))
        }
    }
}
#endif
