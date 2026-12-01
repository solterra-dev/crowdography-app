import AVFoundation
import Foundation

/// What the camera screen shows and changes (build 27, Jeff 2026-11-30: zoom, focus, exposure, manual controls and a selfie
/// camera). Filled in from the camera itself each time the camera changes, so every phone shows only what its own lenses can do.
final class CameraControls: ObservableObject {
    /// A lens button: the camera's zoom factor, and what the button says (0.5, 1, 2, 5).
    struct Stop: Identifiable, Equatable { let factor: CGFloat; let label: String; var id: String { label } }

    @Published var lens: CameraController.Lens = .back

    /// Build 27 (Jeff 2026-11-30): video in 1080p or 4K, and the photo size. Both kept on the phone for next time.
    enum VideoQuality: String { case hd1080, uhd4K
        var label: String { self == .uhd4K ? "4K" : "1080p" }
    }
    struct PhotoSize: Identifiable, Equatable {
        let width: Int32; let height: Int32
        var id: String { "\(width)x\(height)" }
        var megapixels: Int { Int(Double(width) * Double(height) / 1_000_000) }   // whole millions, as Apple names them: 12, 24, 48
        var label: String { "\(megapixels) MP" }
    }
    @Published var videoQuality: VideoQuality = CameraControls.savedQuality
    @Published private(set) var can4K = true
    @Published private(set) var photoSizes: [PhotoSize] = []
    @Published var photoSize: PhotoSize?
    static var savedQuality: VideoQuality {
        VideoQuality(rawValue: UserDefaults.standard.string(forKey: "camera.videoQuality") ?? "") ?? .uhd4K
    }
    func saveChoices() {
        UserDefaults.standard.set(videoQuality.rawValue, forKey: "camera.videoQuality")
        if let p = photoSize { UserDefaults.standard.set(p.megapixels, forKey: "camera.photoMegapixels") }
    }
    @Published private(set) var stops: [Stop] = []
    /// The camera's zoom factor right now, and its range on this phone.
    @Published var zoom: CGFloat = 1
    @Published private(set) var minZoom: CGFloat = 1
    @Published private(set) var maxZoom: CGFloat = 1
    /// The zoom factor that the phone's own camera calls 1x (on a phone with an ultra wide lens, the ultra wide is 1.0).
    @Published private(set) var oneX: CGFloat = 1

    /// Brightness, in stops from what the camera would choose.
    @Published var brightness: Float = 0
    @Published private(set) var minBrightness: Float = -2
    @Published private(set) var maxBrightness: Float = 2

    /// Manual mode: shutter time in seconds, light sensitivity (ISO) and focus (0 close to 1 far).
    @Published var manual = false
    @Published var shutter: Double = 1.0 / 60
    @Published var iso: Float = 100
    @Published var focus: Float = 0.5
    @Published private(set) var shortestShutter: Double = 1.0 / 8000
    @Published private(set) var longestShutter: Double = 1.0 / 30
    @Published private(set) var minISO: Float = 50
    @Published private(set) var maxISO: Float = 3200
    @Published private(set) var canManualFocus = false
    @Published private(set) var canManualExposure = false

    /// Focus and exposure are held where the person pressed and held, until they tap again or go back to automatic.
    @Published var locked = false

    /// The zoom shown to the person, like the phone's own camera: 0.5x, 1x, 2.4x.
    var shownZoom: CGFloat { zoom / max(oneX, 0.0001) }

    @MainActor func load(from d: AVCaptureDevice) {
        lens = d.position == .front ? .front : .back
        let switches = d.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
        let hasUltraWide = d.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
        oneX = hasUltraWide ? (switches.first ?? 1) : 1
        minZoom = d.minAvailableVideoZoomFactor
        maxZoom = min(d.maxAvailableVideoZoomFactor, oneX * 15)
        var s: [Stop] = []
        if hasUltraWide { s.append(Stop(factor: minZoom, label: Self.label(minZoom / oneX))) }
        s.append(Stop(factor: oneX, label: "1"))
        let tele = hasUltraWide ? (switches.count > 1 ? switches.last : nil) : switches.first
        if oneX * 2 <= maxZoom, tele.map({ abs($0 - oneX * 2) > 0.3 }) ?? true { s.append(Stop(factor: oneX * 2, label: "2")) }
        if let tele, tele <= maxZoom { s.append(Stop(factor: tele, label: Self.label(tele / oneX))) }
        stops = s.sorted { $0.factor < $1.factor }
        zoom = d.videoZoomFactor
        minBrightness = max(d.minExposureTargetBias, -3); maxBrightness = min(d.maxExposureTargetBias, 3)
        brightness = 0
        let f = d.activeFormat
        shortestShutter = f.minExposureDuration.seconds
        longestShutter = min(f.maxExposureDuration.seconds, 1.0 / Double(Config.maxFramesPerSecond))
        minISO = f.minISO; maxISO = f.maxISO
        iso = min(max(d.iso, minISO), maxISO)
        shutter = min(max(d.exposureDuration.seconds.isFinite ? d.exposureDuration.seconds : 1.0 / 60, shortestShutter), longestShutter)
        focus = d.lensPosition
        canManualFocus = d.isLockingFocusWithCustomLensPositionSupported
        canManualExposure = d.isExposureModeSupported(.custom)
        manual = false; locked = false
        can4K = d.supportsSessionPreset(.hd4K3840x2160)
        var sizes: [PhotoSize] = []
        for dim in d.activeFormat.supportedMaxPhotoDimensions {
            let p = PhotoSize(width: dim.width, height: dim.height)
            if !sizes.contains(where: { $0.megapixels == p.megapixels }) { sizes.append(p) }
        }
        sizes.sort { (a: PhotoSize, b: PhotoSize) -> Bool in a.megapixels < b.megapixels }
        photoSizes = sizes
        let wanted: Int = UserDefaults.standard.integer(forKey: "camera.photoMegapixels")
        let fitting: PhotoSize? = sizes.last(where: { (p: PhotoSize) -> Bool in wanted == 0 || p.megapixels <= wanted })
        photoSize = fitting ?? sizes.first
    }

    /// 0.5, 1, 2, 2.4, 5: whole numbers without a decimal.
    static func label(_ v: CGFloat) -> String {
        let r = (v * 10).rounded() / 10
        return r == r.rounded() ? String(format: "%.0f", r) : String(format: "%.1f", r)
    }

    /// A shutter time the way cameras write it: 1/60, 1/2000.
    static func shutterLabel(_ s: Double) -> String {
        s >= 0.5 ? String(format: "%.1f s", s) : "1/\(Int((1 / s).rounded()))"
    }
}
