import AVFoundation
import LuaRuntime

/// Measures distances with the Face ID camera or the LiDAR scanner, for
/// `camera.depth`. Used once.
///
/// It has a capture session of its own, as the formats with the best depth
/// do not suit photos. iOS runs one session at a time, so `AppCamera` stops
/// its own meanwhile.
final class DepthCapture: NSObject, AVCaptureDepthDataOutputDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let output = AVCaptureDepthDataOutput()
    private let device: AVCaptureDevice
    private let rotation: AVCaptureDevice.RotationCoordinator
    private let wanted: Int
    /// Frames arrive here, and the rest of the state is used only here.
    private let queue = DispatchQueue(label: "DepthCapture", qos: .userInitiated)
    private var completion: ((Result<LuaDepthMap, Error>) -> Void)?
    private var sum: LuaDepthSum?
    private var firstTime: Double?
    private var calibration: AVCameraCalibrationData?

    /// The projector and the exposure need a moment.
    private static let warmUp = 0.5

    /// `completion` is called once, on any thread, if `start` does not throw.
    init(_ position: LuaCameraSettings.Position, frames: Int,
         completion: @escaping (Result<LuaDepthMap, Error>) -> Void) throws {
        let type: AVCaptureDevice.DeviceType = position == .front ? .builtInTrueDepthCamera : .builtInLiDARDepthCamera
        guard let device = AVCaptureDevice.default(type, for: .video, position: position == .front ? .front : .back) else {
            throw LuaServiceError(position == .front ? "this device has no Face ID camera"
                : "this device has no LiDAR scanner, which only Pro models have", .unsupported)
        }
        self.device = device
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        wanted = frames
        self.completion = completion
        super.init()
    }

    /// The finest depth, preferably of the shape of photos, with the
    /// smallest picture that comes with it.
    private static func bestFormat(of device: AVCaptureDevice) -> (video: AVCaptureDevice.Format, depth: AVCaptureDevice.Format)? {
        func size(_ format: AVCaptureDevice.Format) -> CMVideoDimensions {
            CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        }
        func pixels(_ format: AVCaptureDevice.Format) -> Int { Int(size(format).width) * Int(size(format).height) }
        func isPhotoShaped(_ format: AVCaptureDevice.Format) -> Bool { size(format).width * 3 == size(format).height * 4 }
        let all = device.formats.flatMap { video in
            video.supportedDepthDataFormats
                .filter { CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_DepthFloat32 }
                .map { (video: video, depth: $0) }
        }
        let shaped = all.filter { isPhotoShaped($0.depth) }
        return (shaped.isEmpty ? all : shaped).max { a, b in
            let (finer, other) = (pixels(a.depth), pixels(b.depth))
            return finer == other ? pixels(a.video) > pixels(b.video) : finer < other
        }
    }

    /// Takes a moment; not for the main thread.
    func start() throws {
        let unavailable = LuaServiceError("the camera cannot be used now; the app must be open on screen", .unavailable)
        guard let format = Self.bestFormat(of: device) else {
            throw LuaServiceError("this camera does not measure distances", .unsupported)
        }
        guard let input = try? AVCaptureDeviceInput(device: device) else { throw unavailable }
        session.beginConfiguration()
        session.automaticallyConfiguresApplicationAudioSession = false
        session.sessionPreset = .inputPriority
        // The distances come along with a picture, which nobody looks at.
        let video = AVCaptureVideoDataOutput()
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            throw unavailable
        }
        session.addInput(input)
        guard session.canAddOutput(video) else {
            session.commitConfiguration()
            throw unavailable
        }
        session.addOutput(video)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            throw unavailable
        }
        session.addOutput(output)
        // iOS would smooth over time and make up what is missing; the
        // average of frames as they are is better.
        output.isFilteringEnabled = false
        output.alwaysDiscardsLateDepthData = true
        output.setDelegate(self, callbackQueue: queue)
        do {
            try device.lockForConfiguration()
            device.activeFormat = format.video
            device.activeDepthDataFormat = format.depth
            device.unlockForConfiguration()
        } catch {
            session.commitConfiguration()
            throw unavailable
        }
        if let connection = output.connection(with: .depthData) {
            connection.isEnabled = true
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
        }
        session.commitConfiguration()
        session.startRunning()
        guard session.isRunning else { throw unavailable }
        // At the slowest, ten frames a second.
        queue.asyncAfter(deadline: .now() + 5 + Double(wanted) / 10) { [weak self] in
            self?.finish(.failure(LuaServiceError("the sensor gave no distances", .unavailable)))
        }
    }

    /// Not for the queue that frames arrive on.
    func stop() { if session.isRunning { session.stopRunning() } }

    func cancel() {
        queue.async { [self] in finish(.failure(CancellationError())) }
    }

    private func finish(_ result: Result<LuaDepthMap, Error>) {
        completion?(result)
        completion = nil
    }

    func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData, timestamp: CMTime,
                         connection: AVCaptureConnection) {
        guard completion != nil else { return }
        let time = timestamp.seconds
        let first = firstTime ?? time
        firstTime = first
        guard time - first >= Self.warmUp else { return }
        let depth = depthData.depthDataType == kCVPixelFormatType_DepthFloat32 ? depthData
            : depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
        let map = depth.depthDataMap
        let width = CVPixelBufferGetWidth(map), height = CVPixelBufferGetHeight(map)
        if sum == nil { sum = LuaDepthSum(width: width, height: height) }
        guard let sum, sum.width == width, sum.height == height else { return }
        CVPixelBufferLockBaseAddress(map, .readOnly)
        if let rows = CVPixelBufferGetBaseAddress(map) {
            sum.add(rows, bytesPerRow: CVPixelBufferGetBytesPerRow(map))
        }
        CVPixelBufferUnlockBaseAddress(map, .readOnly)
        calibration = depth.cameraCalibrationData ?? calibration
        if sum.frames >= wanted { finish(.success(result(of: sum))) }
    }

    private func result(of sum: LuaDepthSum) -> LuaDepthMap {
        let map: LuaDepthMap
        if let calibration, calibration.intrinsicMatrixReferenceDimensions.width > 0 {
            let lens = calibration.intrinsicMatrix
            let scale = Double(sum.width) / calibration.intrinsicMatrixReferenceDimensions.width
            map = LuaDepthMap(width: sum.width, height: sum.height, distances: sum.average,
                              focalLength: Double(lens.columns.0.x) * scale,
                              centerX: Double(lens.columns.2.x) * scale, centerY: Double(lens.columns.2.y) * scale)
        } else {
            let angle = Double(device.activeFormat.videoFieldOfView) * .pi / 180
            map = LuaDepthMap(width: sum.width, height: sum.height, distances: sum.average,
                              focalLength: Double(sum.width) / 2 / tan(angle / 2))
        }
        return map.rotated(by: Int(rotation.videoRotationAngleForHorizonLevelCapture))
    }
}
