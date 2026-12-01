import AVFoundation
import CoreLocation
import CoreMedia
import Foundation

/// The camera. Films with Apple's own capture pipeline only: no filters, no effects, nothing generated.
/// Video is HEVC at up to 4K and 30 frames a second (Jeff 2026-11-15: 4K at most, no gigabyte-a-minute formats).
/// Photos are native HEIC, kept byte for byte.
final class CameraController: NSObject {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.crowdography.camera")
    private let movieOutput = AVCaptureMovieFileOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private var configured = false
    private var cameraDevice: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?
    /// Build 27 (Jeff 2026-11-30): which way is up, from how the phone is held, so a clip or photo taken sideways is not saved sideways.
    private var rotation: AVCaptureDevice.RotationCoordinator?   // read and set on the main queue only
    /// What the camera screen shows: lens, zoom, focus and exposure (build 27).
    let controls = CameraControls()
    /// Build 21: a data track in the video file itself, carrying where the phone was and which way the camera pointed
    /// (Jeff 2026-11-26). Written while recording, so it is part of the original and inside the proof.
    private var metadataInput: AVCaptureMetadataInput?
    static let aimIdentifier = AVMetadataIdentifier(rawValue: "mdta/com.crowdography.camera.aim")

    /// Called on the main queue when a piece really starts (first frames on disk).
    var onPieceStarted: (@MainActor (URL, Date) -> Void)?
    /// Called on the main queue when a piece is closed. `hitLimit` is true when the 15-minute limit closed it.
    var onPieceFinished: (@MainActor (URL, Bool, Error?) -> Void)?
    private var photoHandlers: [Int64: (Result<Data, Error>) -> Void] = [:]
    private let handlerLock = NSLock()

    enum CameraError: LocalizedError {
        case noCamera, noPermission, setupFailed
        var errorDescription: String? {
            switch self {
            case .noCamera: return "No camera is available."
            case .noPermission: return "Crowdography needs the camera and microphone. Turn them on in Settings."
            case .setupFailed: return "The camera could not be started."
            }
        }
    }

    static func requestPermissions() async -> Bool {
        let v = await AVCaptureDevice.requestAccess(for: .video)
        let a = await AVCaptureDevice.requestAccess(for: .audio)
        return v && a
    }

    func configure() async throws {
        guard await Self.requestPermissions() else { throw CameraError.noPermission }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            queue.async {
                do { try self.configureOnQueue(); c.resume() } catch { c.resume(throwing: error) }
            }
        }
        await deviceChanged()
    }

    // MARK: build 27 (Jeff 2026-11-30): lenses, selfie camera, zoom, focus, exposure and the right way up

    enum Lens: String { case back, front }

    /// The best camera on that side: on the back, the multi-lens camera that zooms smoothly from ultra wide to telephoto.
    private static func device(_ lens: Lens) -> AVCaptureDevice? {
        if lens == .front {
            return AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
        for t in [AVCaptureDevice.DeviceType.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera] {
            if let d = AVCaptureDevice.default(t, for: .video, position: .back) { return d }
        }
        return nil
    }

    /// Build 27 (Jeff 2026-11-30): 4K or 1080p, as chosen; and photos may use the largest size this camera can take.
    private var quality: CameraControls.VideoQuality = CameraControls.savedQuality
    private func applyPreset() {
        let want: AVCaptureSession.Preset = quality == .uhd4K ? .hd4K3840x2160 : .hd1920x1080
        for p in [want, .hd1920x1080, .high] where session.canSetSessionPreset(p) { session.sessionPreset = p; break }
        let dims = cameraDevice?.activeFormat.supportedMaxPhotoDimensions ?? []
        if let big = dims.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) { photoOutput.maxPhotoDimensions = big }
    }

    /// Switches between 4K and 1080p video. Not while recording.
    func setVideoQuality(_ q: CameraControls.VideoQuality) async {
        guard !movieOutput.isRecording else { return }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            queue.async {
                self.quality = q
                try? ExceptionGuard.run {
                    self.session.beginConfiguration()
                    defer { self.session.commitConfiguration() }
                    self.applyPreset()
                    self.setUpOutputConnections()
                }
                try? ExceptionGuard.run { try self.lockFrameRate() }
                c.resume()
            }
        }
        await deviceChanged()
    }

    /// HEVC for video, and never mirrored: a selfie is saved as the scene really was, like the phone's own camera does.
    private func setUpOutputConnections() {
        if let conn = movieOutput.connection(with: .video) {
            if movieOutput.availableVideoCodecTypes.contains(.hevc) {
                movieOutput.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: conn)
            }
            if conn.isVideoMirroringSupported { conn.automaticallyAdjustsVideoMirroring = false; conn.isVideoMirrored = false }
            if conn.isVideoRotationAngleSupported(90) { conn.videoRotationAngle = 90 }
        }
        if let conn = photoOutput.connection(with: .video), conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false; conn.isVideoMirrored = false
        }
    }

    /// Switches between the back camera and the selfie camera. Not while recording: one recording stays on one camera.
    func switchLens(to lens: Lens) async throws {
        guard !movieOutput.isRecording, let new = Self.device(lens) else { return }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try ExceptionGuard.run {
                        let input = try AVCaptureDeviceInput(device: new)
                        self.session.beginConfiguration()
                        defer { self.session.commitConfiguration() }
                        if let old = self.videoInput { self.session.removeInput(old) }
                        guard self.session.canAddInput(input) else {
                            if let old = self.videoInput, self.session.canAddInput(old) { self.session.addInput(old) }
                            throw CameraError.setupFailed
                        }
                        self.session.addInput(input)
                        self.videoInput = input; self.cameraDevice = new
                        self.applyPreset()
                        self.setUpOutputConnections()
                    }
                    try? ExceptionGuard.run { try self.lockFrameRate() }
                    c.resume()
                } catch { c.resume(throwing: error) }
            }
        }
        await deviceChanged()
    }

    /// After the camera changed: a new up-and-down reader, and the screen's controls set to what this camera can do.
    @MainActor private func deviceChanged() async {
        let d: AVCaptureDevice? = await withCheckedContinuation { c in queue.async { c.resume(returning: self.cameraDevice) } }
        guard let d else { return }
        rotation = AVCaptureDevice.RotationCoordinator(device: d, previewLayer: nil)
        controls.load(from: d)
    }

    /// The angle a clip or photo should be saved at, from how the phone is held right now.
    @MainActor private func captureAngle() -> CGFloat {
        rotation?.videoRotationAngleForHorizonLevelCapture ?? 90
    }

    /// Runs a change on the camera, locked for configuration, on the camera's own queue. Refusals are ignored: a control
    /// that does not take simply stays where it was.
    private func adjust(_ change: @escaping (AVCaptureDevice) throws -> Void) {
        queue.async {
            guard let d = self.cameraDevice else { return }
            try? ExceptionGuard.run {
                try d.lockForConfiguration()
                defer { d.unlockForConfiguration() }
                try change(d)
            }
        }
    }

    /// Zoom, as the camera's own zoom factor. `smooth` glides there, for the lens buttons; a pinch sets it at once.
    func setZoom(_ factor: CGFloat, smooth: Bool) {
        adjust { d in
            let f = min(max(factor, d.minAvailableVideoZoomFactor), d.maxAvailableVideoZoomFactor)
            if smooth { d.ramp(toVideoZoomFactor: f, withRate: 8) } else { d.cancelVideoZoomRamp(); d.videoZoomFactor = f }
        }
    }

    /// Tap: focus and exposure on that spot, still following the scene. Press and hold: focus and exposure there, then held.
    /// `point` is in the camera's own coordinates (0 to 1), from the preview.
    func focus(at point: CGPoint, lock: Bool) {
        adjust { d in
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = point }
            let fm: AVCaptureDevice.FocusMode = lock ? .autoFocus : .continuousAutoFocus
            if d.isFocusModeSupported(fm) { d.focusMode = fm }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = point }
            let em: AVCaptureDevice.ExposureMode = lock ? .autoExpose : .continuousAutoExposure
            if d.isExposureModeSupported(em) { d.exposureMode = em }
            d.isSubjectAreaChangeMonitoringEnabled = !lock
        }
    }

    /// Back to fully automatic: focus and exposure follow the middle of the picture, brightness neutral.
    func resetAutomatic() {
        adjust { d in
            let mid = CGPoint(x: 0.5, y: 0.5)
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = mid }
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = mid }
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            d.setExposureTargetBias(0, completionHandler: nil)
        }
    }

    /// Brighter or darker than the camera would choose by itself, in stops.
    func setBrightness(_ bias: Float) {
        adjust { d in d.setExposureTargetBias(min(max(bias, d.minExposureTargetBias), d.maxExposureTargetBias), completionHandler: nil) }
    }

    /// Manual exposure: shutter time in seconds and light sensitivity (ISO). Kept within what the camera and 30 frames a second allow.
    func setManualExposure(seconds: Double, iso: Float) {
        adjust { d in
            guard d.isExposureModeSupported(.custom) else { return }
            let f = d.activeFormat
            let longest = min(f.maxExposureDuration.seconds, 1.0 / Double(Config.maxFramesPerSecond))
            let s = min(max(seconds, f.minExposureDuration.seconds), longest)
            d.setExposureModeCustom(duration: CMTime(seconds: s, preferredTimescale: 1_000_000), iso: min(max(iso, f.minISO), f.maxISO), completionHandler: nil)
        }
    }

    /// Manual focus: 0 is closest, 1 is farthest.
    func setManualFocus(_ position: Float) {
        adjust { d in
            guard d.isLockingFocusWithCustomLensPositionSupported else { return }
            d.setFocusModeLocked(lensPosition: min(max(position, 0), 1), completionHandler: nil)
        }
    }

    private func configureOnQueue() throws {
        if !configured {
            try ExceptionGuard.run { try self.buildSession() }      // begins and commits the configuration
            try? ExceptionGuard.run { try self.lockFrameRate() }    // after the commit, when the 4K format is active; not fatal if refused
            configured = true
        }
        // Starting the camera must happen AFTER the configuration is committed (build 10 did it before, which closed the app).
        if !session.isRunning { try ExceptionGuard.run { self.session.startRunning() } }
    }

    private func buildSession() throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach { session.removeInput($0) }      // a clean start if an earlier try stopped half way
        session.outputs.forEach { session.removeOutput($0) }

        guard let cam = Self.device(.back) else { throw CameraError.noCamera }
        let camIn = try AVCaptureDeviceInput(device: cam)
        guard session.canAddInput(camIn) else { throw CameraError.setupFailed }
        session.addInput(camIn)
        cameraDevice = cam; videoInput = camIn
        if let mic = AVCaptureDevice.default(for: .audio), let micIn = try? AVCaptureDeviceInput(device: mic), session.canAddInput(micIn) {
            session.addInput(micIn)
        }

        guard session.canAddOutput(movieOutput) else { throw CameraError.setupFailed }
        session.addOutput(movieOutput)
        guard session.canAddOutput(photoOutput) else { throw CameraError.setupFailed }
        session.addOutput(photoOutput)
        movieOutput.maxRecordedDuration = CMTime(seconds: Config.maxPieceSeconds, preferredTimescale: 600)
        applyPreset()
        setUpOutputConnections()
        photoOutput.maxPhotoQualityPrioritization = .quality
        try? ExceptionGuard.run { self.addDataTrack() }   // never stops the camera: without it the separate signed path still has everything
    }

    /// Connects a timed data track to the movie output: the standard location format, plus the camera direction as short text.
    private func addDataTrack() {
        let specs: [[String: Any]] = [
            [kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: AVMetadataIdentifier.quickTimeMetadataLocationISO6709.rawValue,
             kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709 as String],
            [kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: Self.aimIdentifier.rawValue,
             kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: kCMMetadataBaseDataType_UTF8 as String],
        ]
        var desc: CMFormatDescription?
        guard CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: kCFAllocatorDefault, metadataType: kCMMetadataFormatType_Boxed,
                                                                          metadataSpecifications: specs as CFArray, formatDescriptionOut: &desc) == noErr,
              let desc else { return }
        let input = AVCaptureMetadataInput(formatDescription: desc, clock: CMClockGetHostTimeClock())
        guard session.canAddInput(input) else { return }
        session.addInputWithNoConnections(input)
        let conn = AVCaptureConnection(inputPorts: input.ports, output: movieOutput)
        guard session.canAddConnection(conn) else { session.removeInput(input); return }
        session.addConnection(conn)
        metadataInput = input
    }

    /// Adds one location reading to the data track of the piece being recorded (ignored between pieces).
    func appendLocation(_ l: CLLocation) {
        let text = CameraAim.iso6709(lat: l.coordinate.latitude, lng: l.coordinate.longitude, altitude: l.verticalAccuracy >= 0 ? l.altitude : nil)
        appendItem(AVMetadataIdentifier.quickTimeMetadataLocationISO6709, text, kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709 as String)
    }
    /// Adds one camera-direction reading to the data track.
    func appendAim(_ text: String) { appendItem(Self.aimIdentifier, text, kCMMetadataBaseDataType_UTF8 as String) }

    private func appendItem(_ id: AVMetadataIdentifier, _ value: String, _ dataType: String) {
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        queue.async {
            guard let input = self.metadataInput, self.movieOutput.isRecording else { return }
            let item = AVMutableMetadataItem()
            item.identifier = id
            item.value = value as NSString
            item.dataType = dataType
            let group = AVTimedMetadataGroup(items: [item], timeRange: CMTimeRange(start: now, duration: .invalid))
            try? ExceptionGuard.run { try input.append(group) }
        }
    }

    private func lockFrameRate() throws {
        guard let cam = cameraDevice else { return }
        try cam.lockForConfiguration()
        defer { cam.unlockForConfiguration() }
        let d = CMTime(value: 1, timescale: Config.maxFramesPerSecond)
        let ok = cam.activeFormat.videoSupportedFrameRateRanges.contains { $0.minFrameDuration <= d && d <= $0.maxFrameDuration }
        if ok { cam.activeVideoMinFrameDuration = d; cam.activeVideoMaxFrameDuration = d }
    }

    var isRecording: Bool { movieOutput.isRecording }

    @MainActor func startPiece(to url: URL) {
        let angle = captureAngle()   // build 27: saved the way the phone is held when the recording starts
        queue.async {
            if let conn = self.movieOutput.connection(with: .video), conn.isVideoRotationAngleSupported(angle) { conn.videoRotationAngle = angle }
            do { try ExceptionGuard.run { self.movieOutput.startRecording(to: url, recordingDelegate: self) } }
            catch { let e = error; Task { @MainActor in self.onPieceFinished?(url, false, e) } }
        }
    }

    /// Turns the camera off. Used at sign out, so it is not left running behind the log-in screen. configure() turns it back on.
    func stop() {
        queue.async { try? ExceptionGuard.run { if self.session.isRunning { self.session.stopRunning() } } }
    }

    func stopPiece() {
        queue.async { try? ExceptionGuard.run { if self.movieOutput.isRecording { self.movieOutput.stopRecording() } } }
    }

    @MainActor func capturePhoto() async throws -> Data {
        let angle = captureAngle()   // build 27: the way the phone is held as the shutter fires
        let size = controls.photoSize   // build 27: the photo size chosen on the camera screen
        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, Error>) in
            queue.async {
                var registered: Int64?
                do {
                    try ExceptionGuard.run {
                        let settings = self.photoOutput.availablePhotoCodecTypes.contains(.hevc)
                            ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                            : AVCapturePhotoSettings()
                        settings.photoQualityPrioritization = .quality
                        if let size, size.width <= self.photoOutput.maxPhotoDimensions.width, size.height <= self.photoOutput.maxPhotoDimensions.height {
                            settings.maxPhotoDimensions = CMVideoDimensions(width: size.width, height: size.height)
                        }
                        if let conn = self.photoOutput.connection(with: .video), conn.isVideoRotationAngleSupported(angle) { conn.videoRotationAngle = angle }
                        self.handlerLock.lock(); self.photoHandlers[settings.uniqueID] = { c.resume(with: $0) }; self.handlerLock.unlock()
                        registered = settings.uniqueID
                        self.photoOutput.capturePhoto(with: settings, delegate: self)
                    }
                } catch {
                    // Answer exactly once: through the registered handler if there is one, otherwise directly.
                    self.handlerLock.lock(); let h = registered.flatMap { self.photoHandlers.removeValue(forKey: $0) }; self.handlerLock.unlock()
                    if let h { h(.failure(error)) } else if registered == nil { c.resume(throwing: error) }
                }
            }
        }
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        let started = Date()
        Task { @MainActor in self.onPieceStarted?(fileURL, started) }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        var hitLimit = false
        var realError = error
        if let ns = error as NSError? {
            let finished = (ns.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) ?? false
            if ns.code == AVError.maximumDurationReached.rawValue { hitLimit = true }
            if finished { realError = nil }
        }
        let err = realError, limit = hitLimit
        Task { @MainActor in self.onPieceFinished?(outputFileURL, limit, err) }
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        handlerLock.lock(); let handler = photoHandlers.removeValue(forKey: photo.resolvedSettings.uniqueID); handlerLock.unlock()
        if let error { handler?(.failure(error)); return }
        guard let data = photo.fileDataRepresentation() else { handler?(.failure(CameraError.setupFailed)); return }
        handler?(.success(data))
    }
}
