import AVFoundation
import LuaRuntime
import Photos
import UIKit

/// The phone's camera, for the `camera` library.
///
/// Focus, exposure and white balance are the phone's own unless a script
/// chooses them, and the back camera is the phone's combination of lenses,
/// which it switches between by itself, as in the Camera app.
final class AppCamera: NSObject, LuaCameraSource, @unchecked Sendable {
    static let shared = AppCamera()

    /// For `CameraPreview`.
    let session = AVCaptureSession()
    /// Sent, on any thread, when `device` changes.
    static let deviceChanged = Notification.Name("AppCamera.deviceChanged")

    /// Everything about the session happens here.
    private let control = DispatchQueue(label: "AppCamera")
    /// Frames and barcodes arrive here.
    private let frames = DispatchQueue(label: "AppCamera.frames", qos: .userInitiated)

    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let metadataOutput = AVCaptureMetadataOutput()

    // Used only on `control`.
    private var settings = LuaCameraSettings()
    private var input: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var isWanted = false
    private var photos: [Int64: PhotoReceiver] = [:]
    private var recording: Recording?

    // Used only on `frames`.
    private var lastFrame = 0.0
    private var barcodes: [LuaBarcode] = []
    private var barcodesTime = 0.0

    /// Guards the rest, which several queues use.
    private let lock = NSLock()
    /// Who waits for the next picture, by number.
    private var pictureWaiters: [Int: CheckedContinuation<LuaPicture, Error>] = [:]
    private var nextWaiter = 0
    private var handler: (@Sendable (LuaCameraFrame) -> Void)?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var _device: AVCaptureDevice?
    /// When the picture last started to change because of us.
    private var changed = 0.0

    /// The camera in use.
    var device: AVCaptureDevice? { lock.withLock { _device } }

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session,
                                               queue: nil) { [weak self] _ in
            // Such as after iOS restarted its media services.
            self?.control.async { [weak self] in
                guard let self, isWanted, !session.isRunning else { return }
                session.startRunning()
            }
        }
    }

    func authorize() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }

    // MARK: On and off

    func use(_ settings: LuaCameraSettings) throws {
        try control.sync {
            let device = try Self.device(for: settings)
            try Self.check(settings, on: device)
            if recording != nil, input?.device != device {
                throw LuaServiceError("this cannot be changed while recording")
            }
            guard isWanted else {
                self.settings = settings
                return
            }
            try connect(device)
            try apply(settings, to: device)
            self.settings = settings
            noteChange()
        }
    }

    func start(handler: @escaping @Sendable (LuaCameraFrame) -> Void) throws {
        try control.sync {
            let device = try Self.device(for: settings)
            try connect(device)
            lock.withLock { self.handler = handler }
            isWanted = true
            if !session.isRunning { session.startRunning() }
            guard session.isRunning else {
                isWanted = false
                lock.withLock { self.handler = nil }
                throw LuaServiceError("the camera cannot be used now; the app must be open on screen")
            }
            // The light goes off with the session, so this comes after it.
            try? apply(settings, to: device)
            noteChange()
        }
        KeepAwake.set(.camera, true)
    }

    func stop() {
        lock.withLock { handler = nil }
        control.async { [self] in
            isWanted = false
            if recording != nil {
                movieOutput.stopRecording()  // recordingEnded does the rest
            } else {
                session.stopRunning()
            }
        }
        KeepAwake.set(.camera, false)
    }

    private func noteChange() {
        lock.withLock { changed = ProcessInfo.processInfo.systemUptime }
    }

    // MARK: Lenses and settings

    private static func device(for settings: LuaCameraSettings) throws -> AVCaptureDevice {
        let types: [AVCaptureDevice.DeviceType]
        if settings.position == .front {
            types = [.builtInWideAngleCamera, .builtInTrueDepthCamera, .builtInUltraWideCamera]
        } else if settings.isManual {
            // Combinations of lenses have no manual settings.
            types = settings.zoom < 1 ? [.builtInUltraWideCamera, .builtInWideAngleCamera] : [.builtInWideAngleCamera]
        } else {
            types = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        }
        let position: AVCaptureDevice.Position = settings.position == .front ? .front : .back
        for type in types {
            if let device = AVCaptureDevice.default(type, for: .video, position: position) { return device }
        }
        throw LuaServiceError("this device has no \(settings.position.rawValue) camera")
    }

    /// The device's zoom factor that shows what the main lens does, which
    /// scripts call 1.
    private static func mainZoom(of device: AVCaptureDevice) -> Double {
        if device.position == .back, device.deviceType == .builtInUltraWideCamera { return 2 }
        guard device.constituentDevices.first?.deviceType == .builtInUltraWideCamera,
              let factor = device.virtualDeviceSwitchOverVideoZoomFactors.first else { return 1 }
        return factor.doubleValue
    }

    /// Throws when the device cannot do what the settings ask.
    private static func check(_ settings: LuaCameraSettings, on device: AVCaptureDevice) throws {
        func format(_ number: Double) -> String { String(format: "%g", (number * 100).rounded() / 100) }
        let main = mainZoom(of: device)
        let lowest = Double(device.minAvailableVideoZoomFactor) / main
        let highest = Double(device.maxAvailableVideoZoomFactor) / main
        guard settings.zoom >= lowest - 0.001, settings.zoom <= highest else {
            throw LuaServiceError("the zoom must be from \(format(lowest)) to \(format(highest)) on this camera")
        }
        if settings.torch > 0, !device.hasTorch { throw LuaServiceError("this camera has no light") }
        if settings.focus != nil, !device.isLockingFocusWithCustomLensPositionSupported {
            throw LuaServiceError("this camera's focus cannot be set")
        }
        if settings.focusPoint != nil, !device.isFocusPointOfInterestSupported,
           !device.isExposurePointOfInterestSupported {
            throw LuaServiceError("this camera cannot focus on a place")
        }
        if settings.shutter != nil || settings.iso != nil {
            guard device.isExposureModeSupported(.custom) else {
                throw LuaServiceError("this camera's shutter and iso cannot be set")
            }
            let activeFormat = device.activeFormat
            if let shutter = settings.shutter {
                let low = activeFormat.minExposureDuration.seconds, high = activeFormat.maxExposureDuration.seconds
                guard shutter >= low, shutter <= high else {
                    throw LuaServiceError("the shutter must be from 1/\(Int((1 / low).rounded(.down))) to "
                        + "1/\(Int((1 / high).rounded(.up))) of a second on this camera")
                }
            }
            if let iso = settings.iso {
                let low = Double(activeFormat.minISO), high = Double(activeFormat.maxISO)
                guard iso >= low, iso <= high else {
                    throw LuaServiceError("the iso must be from \(format(low)) to \(format(high)) on this camera")
                }
            }
        }
        if settings.whiteBalance != nil, !device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            throw LuaServiceError("this camera's white balance cannot be set")
        }
    }

    /// Values are kept in range here too: AVFoundation ends the app for
    /// others, and the range depends on the format in use.
    private func apply(_ settings: LuaCameraSettings, to device: AVCaptureDevice) throws {
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        let zoom = CGFloat(settings.zoom * Self.mainZoom(of: device))
        device.videoZoomFactor = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)

        // Used from the next change of mode on, so these come first.
        let place = settings.focusPoint.map { point in
            let sensor = point.beforeRotation(by: Int(angle))
            return CGPoint(x: sensor.x, y: sensor.y)
        } ?? CGPoint(x: 0.5, y: 0.5)
        if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = place }
        if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = place }

        if let focus = settings.focus, device.isLockingFocusWithCustomLensPositionSupported {
            device.setFocusModeLocked(lensPosition: Float(focus), completionHandler: nil)
        } else if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        }

        if settings.shutter != nil || settings.iso != nil, device.isExposureModeSupported(.custom) {
            let format = device.activeFormat
            var duration = AVCaptureDevice.currentExposureDuration
            if let shutter = settings.shutter {
                duration = CMTime(seconds: shutter, preferredTimescale: 1_000_000_000)
                duration = CMTimeMinimum(CMTimeMaximum(duration, format.minExposureDuration), format.maxExposureDuration)
            }
            let iso = settings.iso.map { min(max(Float($0), format.minISO), format.maxISO) }
            device.setExposureModeCustom(duration: duration, iso: iso ?? AVCaptureDevice.currentISO,
                                         completionHandler: nil)
        } else if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
        }
        device.setExposureTargetBias(min(max(Float(settings.exposure), device.minExposureTargetBias),
                                         device.maxExposureTargetBias), completionHandler: nil)

        if let kelvin = settings.whiteBalance, device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            var gains = device.deviceWhiteBalanceGains(for: .init(temperature: Float(kelvin), tint: 0))
            let highest = device.maxWhiteBalanceGain
            gains.redGain = min(max(gains.redGain, 1), highest)
            gains.greenGain = min(max(gains.greenGain, 1), highest)
            gains.blueGain = min(max(gains.blueGain, 1), highest)
            device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
        } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            device.whiteBalanceMode = .continuousAutoWhiteBalance
        }

        if device.hasTorch {
            if settings.torch > 0, device.isTorchAvailable, device.isTorchModeSupported(.on) {
                try? device.setTorchModeOn(level: Float(settings.torch))
            } else if device.torchMode != .off, device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
        }
    }

    // MARK: Session

    private static let barcodeKinds: [AVMetadataObject.ObjectType: String] = [
        .qr: "qr", .microQR: "micro_qr", .aztec: "aztec", .dataMatrix: "data_matrix", .pdf417: "pdf417",
        .microPDF417: "micro_pdf417", .ean13: "ean13", .ean8: "ean8", .upce: "upce", .code39: "code39",
        .code39Mod43: "code39", .code93: "code93", .code128: "code128", .itf14: "itf14",
        .interleaved2of5: "interleaved2of5", .codabar: "codabar", .gs1DataBar: "gs1_databar",
        .gs1DataBarExpanded: "gs1_databar", .gs1DataBarLimited: "gs1_databar",
    ]

    /// Makes the session use this camera.
    private func connect(_ device: AVCaptureDevice) throws {
        guard input?.device != device else { return }
        let new: AVCaptureDeviceInput
        do {
            new = try AVCaptureDeviceInput(device: device)
        } catch {
            throw LuaServiceError("the camera cannot be used now: \(error.localizedDescription)")
        }
        session.beginConfiguration()
        // The microphone has the say about the app's audio session.
        session.automaticallyConfiguresApplicationAudioSession = false
        let old = input
        if let old { session.removeInput(old) }
        guard session.canAddInput(new) else {
            if let old { session.addInput(old) }
            session.commitConfiguration()
            throw LuaServiceError("the camera cannot be used now")
        }
        session.addInput(new)
        input = new
        if session.outputs.isEmpty {
            session.sessionPreset = .photo
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            ]
            videoOutput.setSampleBufferDelegate(self, queue: frames)
            metadataOutput.setMetadataObjectsDelegate(self, queue: frames)
            for output in [photoOutput, videoOutput, metadataOutput] as [AVCaptureOutput]
            where session.canAddOutput(output) {
                session.addOutput(output)
            }
        }
        metadataOutput.metadataObjectTypes = metadataOutput.availableMetadataObjectTypes
            .filter { Self.barcodeKinds[$0] != nil }
        session.commitConfiguration()
        choosePhotoSize()

        let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        lock.withLock {
            self.rotation = rotation
            _device = device
        }
        NotificationCenter.default.post(name: Self.deviceChanged, object: nil)
    }

    /// The largest photos up to 12 megapixels, the Camera app's usual size
    /// or near it.
    private func choosePhotoSize() {
        guard let device = input?.device, session.outputs.contains(photoOutput) else { return }
        func pixels(_ size: CMVideoDimensions) -> Int { Int(size.width) * Int(size.height) }
        let sizes = device.activeFormat.supportedMaxPhotoDimensions.sorted { pixels($0) < pixels($1) }
        if let size = sizes.last(where: { pixels($0) <= 12_500_000 }) ?? sizes.first {
            photoOutput.maxPhotoDimensions = size
        }
    }

    /// How far the picture must be turned for the way the phone is held.
    private var angle: CGFloat {
        lock.withLock { rotation }?.videoRotationAngleForHorizonLevelCapture ?? 90
    }

    private func turn(_ output: AVCaptureOutput) -> AVCaptureConnection? {
        guard let connection = output.connection(with: .video), connection.isActive, connection.isEnabled else {
            return nil
        }
        let angle = angle
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        return connection
    }

    // MARK: Photos

    /// Waits until focus, exposure and white balance have found their
    /// values, for a camera that has just come on; at most 3 seconds.
    private func settle() async throws {
        while true {
            let (device, changed) = lock.withLock { (_device, self.changed) }
            let time = ProcessInfo.processInfo.systemUptime - changed
            let isAdjusting = device.map {
                $0.isAdjustingExposure || $0.isAdjustingFocus || $0.isAdjustingWhiteBalance
            } ?? false
            if time > 3 || time > 0.6 && !isAdjusting { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    func takePhoto(to url: URL) async throws {
        // After a request to Siri iOS can take a moment to give it back.
        for _ in 0..<60 where session.isInterrupted || !session.isRunning {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        try await settle()
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            control.async { [self] in
                guard session.isRunning, !session.isInterrupted, turn(photoOutput) != nil else {
                    continuation.resume(throwing: LuaServiceError(
                        "the camera cannot be used now; the app must be open on screen"))
                    return
                }
                let codec: AVVideoCodecType = url.pathExtension.lowercased() == "heic" ? .hevc : .jpeg
                let photo = photoOutput.availablePhotoCodecTypes.contains(codec)
                    ? AVCapturePhotoSettings(format: [AVVideoCodecKey: codec]) : AVCapturePhotoSettings()
                photo.maxPhotoDimensions = photoOutput.maxPhotoDimensions
                let flash: AVCaptureDevice.FlashMode = switch settings.flash {
                case .auto: .auto
                case .on: .on
                case .off: .off
                }
                if photoOutput.supportedFlashModes.contains(flash) { photo.flashMode = flash }
                let id = photo.uniqueID
                let receiver = PhotoReceiver { [weak self] result in
                    continuation.resume(with: result)
                    self?.control.async { self?.photos[id] = nil }
                }
                photos[id] = receiver
                photoOutput.capturePhoto(with: photo, delegate: receiver)
            }
        }
        try data.write(to: url, options: .atomic)
    }

    // MARK: Pictures to look at

    func nextPicture(settled: Bool) async throws -> LuaPicture {
        if settled { try await settle() }
        return try await withCheckedThrowingContinuation { continuation in
            let id = lock.withLock {
                nextWaiter += 1
                pictureWaiters[nextWaiter] = continuation
                return nextWaiter
            }
            // The first picture of a camera that comes on takes a moment.
            DispatchQueue.global().asyncAfter(deadline: .now() + 4) { [self] in
                lock.withLock { pictureWaiters.removeValue(forKey: id) }?.resume(throwing: LuaServiceError(
                    "the camera cannot be used now; the app must be open on screen"))
            }
        }
    }

    private func give(_ buffer: CVPixelBuffer) {
        let waiters = lock.withLock {
            defer { pictureWaiters.removeAll() }
            return pictureWaiters.values.map { $0 }
        }
        guard !waiters.isEmpty else { return }
        let picture = LuaPicture.pixels(buffer, rotation: Int(angle))
        waiters.forEach { $0.resume(returning: picture) }
    }

    func saveToPhotos(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw LuaServiceError("this app may not add to Photos; allow it in Settings, under Privacy & Security")
        }
        let isVideo = ["mov", "mp4"].contains(url.pathExtension.lowercased())
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: isVideo ? .video : .photo, fileURL: url, options: nil)
        }
    }

    // MARK: Videos

    /// A video from its start until the script has been told its length.
    private final class Recording {
        var onStart: CheckedContinuation<Void, Error>?
        var onEnd: CheckedContinuation<TimeInterval, Error>?
    }

    /// How a video ended that nobody waited for, such as when the phone's
    /// storage was full.
    private var ended: Result<TimeInterval, Error>?

    func startRecording(to url: URL, withSound: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            control.async { [self] in
                do {
                    try prepareRecording(withSound: withSound)
                    // AVFoundation does not replace files.
                    if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                } catch {
                    finishRecording()
                    continuation.resume(throwing: error)
                    return
                }
                let recording = Recording()
                recording.onStart = continuation
                self.recording = recording
                movieOutput.startRecording(to: url, recordingDelegate: self)
            }
        }
    }

    private func prepareRecording(withSound: Bool) throws {
        guard isWanted, recording == nil, session.isRunning, !session.isInterrupted else {
            throw LuaServiceError("the camera cannot be used now; the app must be open on screen")
        }
        ended = nil
        var microphone: AVCaptureDeviceInput?
        if withSound {
            guard let device = AVCaptureDevice.default(for: .audio) else {
                throw LuaServiceError("there is no microphone")
            }
            try AppMicrophone.shared.shareWithCamera(true)
            microphone = try AVCaptureDeviceInput(device: device)
        }
        session.beginConfiguration()
        session.sessionPreset = .high
        if let microphone, session.canAddInput(microphone) {
            session.addInput(microphone)
            audioInput = microphone
        }
        let isPossible = session.canAddOutput(movieOutput)
        if isPossible { session.addOutput(movieOutput) }
        session.commitConfiguration()
        AppMicrophone.shared.cameraChanged()
        choosePhotoSize()
        if let device = input?.device { try? apply(settings, to: device) }
        noteChange()
        guard isPossible, let connection = turn(movieOutput) else {
            throw LuaServiceError("this device cannot record video now")
        }
        if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .auto }
    }

    func stopRecording() async throws -> TimeInterval {
        try await withCheckedThrowingContinuation { continuation in
            control.async { [self] in
                if let recording {
                    recording.onEnd = continuation
                    movieOutput.stopRecording()
                } else if let ended {
                    self.ended = nil
                    continuation.resume(with: ended)
                } else {
                    continuation.resume(throwing: LuaServiceError("not recording"))
                }
            }
        }
    }

    /// Makes the session one for photos again.
    private func finishRecording() {
        guard session.outputs.contains(movieOutput) || audioInput != nil else {
            try? AppMicrophone.shared.shareWithCamera(false)
            return
        }
        session.beginConfiguration()
        if session.outputs.contains(movieOutput) { session.removeOutput(movieOutput) }
        if let audioInput { session.removeInput(audioInput) }
        audioInput = nil
        session.sessionPreset = .photo
        session.commitConfiguration()
        try? AppMicrophone.shared.shareWithCamera(false)
        AppMicrophone.shared.cameraChanged()
        choosePhotoSize()
        if isWanted {
            if let device = input?.device { try? apply(settings, to: device) }
            noteChange()
        } else {
            session.stopRunning()
        }
    }

    private func recordingEnded(_ result: Result<TimeInterval, Error>) {
        let recording = recording
        self.recording = nil
        finishRecording()
        if let onStart = recording?.onStart {
            // It ended before it began.
            if case .failure(let error) = result { onStart.resume(throwing: error) } else { onStart.resume() }
        }
        if let onEnd = recording?.onEnd { onEnd.resume(with: result) } else { ended = result }
    }
}

extension AppCamera: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL,
                    from connections: [AVCaptureConnection]) {
        control.async { [self] in
            recording?.onStart?.resume()
            recording?.onStart = nil
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        let seconds = output.recordedDuration.seconds
        let result: Result<TimeInterval, Error>
        // Some errors, such as leaving the app, still leave a good file.
        if let error, (error as NSError).userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool != true {
            result = .failure(LuaServiceError(
                "\(outputFileURL.lastPathComponent): cannot be recorded: \(error.localizedDescription)"))
        } else {
            result = .success(seconds.isFinite ? seconds : 0)
        }
        control.async { [self] in recordingEnded(result) }
    }
}

/// Receives one photo.
private final class PhotoReceiver: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: (Result<Data, Error>) -> Void
    private var data: Data?

    init(completion: @escaping (Result<Data, Error>) -> Void) { self.completion = completion }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if error == nil { data = photo.fileDataRepresentation() }
    }

    /// Always called, and last.
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let data {
            completion(.success(data))
        } else {
            let reason = error.map { ": \($0.localizedDescription)" } ?? ""
            completion(.failure(LuaServiceError("the camera took no photo\(reason)")))
        }
    }
}

// MARK: - What the camera sees

extension AppCamera: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureMetadataOutputObjectsDelegate {
    /// The cells of a frame, before it is turned.
    private static let columns = 64, rows = 48

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        if let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) { give(buffer) }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        // About ten a second, whatever the camera's rate.
        guard time - lastFrame > 0.09 || time < lastFrame, let handler = lock.withLock({ handler }),
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer), let cells = Self.brightness(of: buffer) else {
            return
        }
        lastFrame = time
        // Codes are only reported while they are in view.
        let codes = ProcessInfo.processInfo.systemUptime - barcodesTime < 0.5 ? barcodes : []
        let frame = LuaCameraFrame(time: time, width: Self.columns, height: Self.rows, brightness: cells,
                                   barcodes: codes)
        handler(frame.rotated(by: Int(angle)))
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        barcodesTime = ProcessInfo.processInfo.systemUptime
        barcodes = metadataObjects.compactMap { object in
            guard let code = object as? AVMetadataMachineReadableCodeObject, let text = code.stringValue,
                  let kind = Self.barcodeKinds[code.type] else { return nil }
            return LuaBarcode(text: text, kind: kind, x: code.bounds.midX, y: code.bounds.midY)
        }
    }

    /// The average brightness of each cell, from some of its pixels.
    private static func brightness(of buffer: CVPixelBuffer) -> [UInt8]? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0), height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        guard width >= columns, height >= rows else { return nil }
        let samples = 6  // each way
        var cells = [UInt8]()
        cells.reserveCapacity(columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                var sum = 0
                for i in 0..<samples {
                    let y = (row * samples + i) * height / (rows * samples)
                    for j in 0..<samples {
                        let x = (column * samples + j) * width / (columns * samples)
                        sum += Int(pixels[y * stride + x])
                    }
                }
                cells.append(UInt8(sum / (samples * samples)))
            }
        }
        return cells
    }
}
