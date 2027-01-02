import AVFoundation
import LuaRuntime
import SwiftUI

/// The camera's live picture, for `ui.camera` and `camera.show`.
struct CameraPreview: View {
    /// Whether to fill the space, cutting off the edges.
    let fills: Bool

    var body: some View {
        #if targetEnvironment(simulator)
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            Image(uiImage: SimulatedCamera.picture(at: ProcessInfo.processInfo.systemUptime, height: 640))
                .resizable()
                .aspectRatio(contentMode: fills ? .fill : .fit)
        }
        #else
        PreviewLayer(gravity: fills ? .resizeAspectFill : .resizeAspect)
        #endif
    }

    /// Turns a place on a live picture of this size into one in the photo,
    /// or `nil` beside the picture.
    static func picturePoint(_ place: CGPoint, _ size: CGSize, _ fills: Bool) -> LuaPicturePoint? {
        #if targetEnvironment(simulator)
        let scale = fills ? max(size.width / 3, size.height / 4) : min(size.width / 3, size.height / 4)
        let picture = CGRect(x: (size.width - 3 * scale) / 2, y: (size.height - 4 * scale) / 2,
                             width: 3 * scale, height: 4 * scale)
        let isMirrored = false
        #else
        guard let layer = PreviewView.current?.previewLayer else { return nil }
        let picture = layer.layerRectConverted(fromMetadataOutputRect: CGRect(x: 0, y: 0, width: 1, height: 1))
        // The front camera's picture is a mirror, its photos are not.
        let isMirrored = layer.connection?.isVideoMirrored ?? false
        #endif
        // Not what is cut off, either.
        guard picture.width > 0, picture.height > 0, picture.contains(place),
              CGRect(origin: .zero, size: size).contains(place) else { return nil }
        let x = (place.x - picture.minX) / picture.width
        return LuaPicturePoint(x: isMirrored ? 1 - x : x, y: (place.y - picture.minY) / picture.height)
    }
}

private struct PreviewLayer: UIViewRepresentable {
    let gravity: AVLayerVideoGravity

    func makeUIView(context: Context) -> PreviewView { PreviewView() }

    func updateUIView(_ view: PreviewView, context: Context) {
        view.previewLayer.videoGravity = gravity
    }

    static func dismantleUIView(_ view: PreviewView, coordinator: ()) {
        view.previewLayer.session = nil
    }
}

private final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    /// The one shown last.
    private(set) static weak var current: PreviewView?

    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?

    init() {
        super.init(frame: .zero)
        Self.current = self
        previewLayer.session = AppCamera.shared.session
        NotificationCenter.default.addObserver(self, selector: #selector(deviceChanged),
                                               name: AppCamera.deviceChanged, object: nil)
        followRotation()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private nonisolated func deviceChanged() {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.followRotation() }
        }
    }

    /// Keeps the picture upright however the phone is held.
    private func followRotation() {
        guard let device = AppCamera.shared.device else { return }
        let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        self.rotation = rotation
        observation = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) {
            [weak self] _, change in
            guard let angle = change.newValue else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let connection = self?.previewLayer.connection,
                          connection.isVideoRotationAngleSupported(angle) else { return }
                    connection.videoRotationAngle = angle
                }
            }
        }
    }
}

#if targetEnvironment(simulator)
/// The Simulator has no camera. This makes up one, to try scripts with: in
/// every ten seconds a ball crosses the picture and a QR code is held up.
final class SimulatedCamera: LuaCameraSource, @unchecked Sendable {
    static let shared = SimulatedCamera()
    static let code = "Hello from the Simulator"

    private let lock = NSLock()
    private var timer: DispatchSourceTimer?

    func authorize() async -> Bool { true }

    func use(_ settings: LuaCameraSettings) throws {
        guard settings.zoom >= 0.5, settings.zoom <= 10 else {
            throw LuaServiceError("the zoom must be from 0.5 to 10 on this camera", .unsupported)
        }
    }

    func start(handler: @escaping @Sendable (LuaCameraFrame) -> Void) throws {
        stop()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "SimulatedCamera"))
        timer.schedule(deadline: .now(), repeating: 0.1)
        timer.setEventHandler { handler(Self.frame(at: ProcessInfo.processInfo.systemUptime)) }
        timer.resume()
        lock.withLock { self.timer = timer }
    }

    func stop() {
        lock.withLock {
            timer?.cancel()
            timer = nil
        }
    }

    func nextPicture(settled: Bool) async throws -> LuaPicture {
        guard let image = Self.picture(at: ProcessInfo.processInfo.systemUptime, height: 960).cgImage else {
            throw LuaServiceError("the camera gave no picture", .failed)
        }
        return .image(image)
    }

    func takePhoto(to url: URL) async throws {
        let picture = Self.picture(at: ProcessInfo.processInfo.systemUptime, height: 1600)
        guard let data = url.pathExtension.lowercased() == "heic" ? picture.heicData()
            : picture.jpegData(compressionQuality: 0.9) else {
            throw LuaServiceError("the camera took no photo", .failed)
        }
        try data.write(to: url, options: .atomic)
    }

    func startRecording(to url: URL, withSound: Bool, onEnd: @escaping @Sendable (Error?) -> Void) async throws {
        throw LuaServiceError("the Simulator cannot record video", .unsupported)
    }

    func stopRecording() async throws {}

    func saveToPhotos(_ url: URL) async throws { try await AppCamera.shared.saveToPhotos(url) }

    /// A coin, 2 mm thick with a raised star, on a table 30 cm away that is
    /// seen at a slant.
    func measureDepth(_ position: LuaCameraSettings.Position, frames: Int) async throws -> LuaDepthMap {
        let width = 240, height = 320, focal = 300.0
        var distances = [Float]()
        distances.reserveCapacity(width * height)
        for y in 0..<height {
            for x in 0..<width {
                let dx = Double(x) - Double(width - 1) / 2, dy = Double(y) - Double(height - 1) / 2
                let radius = hypot(dx, dy)
                let star = 45 + 20 * cos(5 * atan2(dx, -dy))
                let rise = (radius < 90 ? 0.002 : 0) + (radius < star ? 0.001 : 0)
                let noise = Double.random(in: -0.0005...0.0005) / Double(frames).squareRoot()
                distances.append(Float(0.3 / (1 - 0.2 * dy / focal) - rise + noise))
            }
        }
        return LuaDepthMap(width: width, height: height, distances: distances, focalLength: focal)
    }

    // MARK: The scene

    /// The ball's center across the picture, while there is one.
    private static func ball(at time: TimeInterval) -> Double? {
        let t = time.truncatingRemainder(dividingBy: 10)
        return t >= 3 && t < 6 ? (t - 3) / 3 : nil
    }

    private static func showsCode(at time: TimeInterval) -> Bool {
        let t = time.truncatingRemainder(dividingBy: 10)
        return t >= 7 && t < 9
    }

    private static func frame(at time: TimeInterval) -> LuaCameraFrame {
        let width = 48, height = 64
        var cells = [UInt8](repeating: 110, count: width * height)
        if let ball = ball(at: time) {
            let center = ball * Double(width)
            for y in 0..<height {
                for x in 0..<width where hypot(Double(x) - center, Double(y) - 32) < 7 { cells[y * width + x] = 230 }
            }
        }
        let codes = showsCode(at: time) ? [LuaBarcode(text: code, kind: "qr", x: 0.5, y: 0.75)] : []
        return LuaCameraFrame(time: time, width: width, height: height, brightness: cells, barcodes: codes,
                              exposure: LuaCameraExposure(aperture: 1.8, shutter: 1 / 60, iso: 200))
    }

    private static let codeImage: CGImage? = {
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(Data(code.utf8), forKey: "inputMessage")
        guard let image = filter?.outputImage else { return nil }
        return CIContext().createCGImage(image, from: image.extent)
    }()

    static func picture(at time: TimeInterval, height: CGFloat) -> UIImage {
        let size = CGSize(width: height * 3 / 4, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.36, green: 0.45, blue: 0.52, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.45, green: 0.38, blue: 0.30, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: height * 0.62, width: size.width, height: height * 0.38))
            NSAttributedString(string: "Simulated camera", attributes: [
                .font: UIFont.systemFont(ofSize: height / 24, weight: .semibold), .foregroundColor: UIColor.white,
            ]).draw(at: CGPoint(x: height / 32, y: height / 32))
            if let ball = ball(at: time) {
                let radius = height * 0.11
                UIColor(red: 0.95, green: 0.76, blue: 0.31, alpha: 1).setFill()
                context.cgContext.fillEllipse(in: CGRect(x: ball * size.width - radius, y: height / 2 - radius,
                                                         width: radius * 2, height: radius * 2))
            }
            if showsCode(at: time), let codeImage {
                let side = height * 0.3
                let place = CGRect(x: (size.width - side) / 2, y: height * 0.75 - side / 2, width: side, height: side)
                UIColor.white.setFill()
                context.fill(place)
                context.cgContext.interpolationQuality = .none
                UIImage(cgImage: codeImage).draw(in: place.insetBy(dx: side * 0.08, dy: side * 0.08))
            }
        }
    }
}
#endif
