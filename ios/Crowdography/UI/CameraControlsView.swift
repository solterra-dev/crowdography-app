import SwiftUI

/// Build 27 (Jeff 2026-11-30: "no zoom or focus or exposure control"; and a selfie option). Lens buttons, the selfie camera,
/// a brightness slider, and a manual mode with shutter time, light sensitivity and focus. Tap the picture to focus there;
/// press and hold to hold focus and exposure; pinch to zoom.
struct CameraControlsView: View {
    @ObservedObject var controls: CameraControls
    let camera: CameraController
    let recording: Bool
    /// Photo mode shows the photo size; video mode shows 1080p or 4K.
    var photoMode = false
    /// Build 28: the buttons turn upright when the phone is held sideways.
    var iconAngle: Double = 0
    /// Build 28: told when the camera changes or goes back to automatic, so the cross hairs return to the middle.
    var onReset: () -> Void = {}
    enum Panel { case none, brightness, manual }
    @State private var panel: Panel = .none
    @State private var switching = false

    var body: some View {
        VStack(spacing: 10) {
            switch panel {
            case .brightness: brightnessPanel
            case .manual: manualPanel
            case .none: EmptyView()
            }
            toolRow   // build 28 (Jeff 2026-12-01): one row, half the height, so the picture stays clear
        }
        .foregroundStyle(.white)
        .onChange(of: controls.lens) { _, _ in panel = .none }
    }

    private var lensButtons: some View {
        HStack(spacing: 4) {
            ForEach(controls.stops) { s in
                let current = nearestStop()?.id == s.id
                Button {
                    controls.zoom = s.factor
                    camera.setZoom(s.factor, smooth: true)
                } label: {
                    Text(current ? CameraControls.label(controls.shownZoom) + "×" : s.label)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(current ? Color.yellow : Color.white)
                        .rotationEffect(.degrees(iconAngle))
                        .frame(width: 30, height: 30)
                        .background(Color.black.opacity(0.55), in: Circle())
                }
                .accessibilityLabel("Zoom \(s.label) times")
            }
        }
        .padding(3).background(Color.black.opacity(0.25), in: Capsule())
    }

    /// The lens button the current zoom belongs to: the highest one at or below it.
    private func nearestStop() -> CameraControls.Stop? {
        controls.stops.last { $0.factor <= controls.zoom + 0.01 } ?? controls.stops.first
    }

    private var toolRow: some View {
        HStack(spacing: 6) {
            tool(controls.lens == .front ? "Back camera" : "Selfie", "arrow.triangle.2.circlepath.camera") {
                guard !switching else { return }
                switching = true
                Task {
                    try? await camera.switchLens(to: controls.lens == .front ? .back : .front)
                    switching = false
                    onReset()
                }
            }
            .disabled(recording || switching)
            if photoMode {
                if controls.photoSizes.count > 1, let size = controls.photoSize {
                    tool(size.label, "photo", text: "\(size.megapixels)MP") {
                        let all = controls.photoSizes
                        let i = all.firstIndex(of: size) ?? 0
                        controls.photoSize = all[(i + 1) % all.count]; controls.saveChoices()
                    }
                }
            } else if controls.can4K {
                tool(controls.videoQuality.label, "film", text: controls.videoQuality == .uhd4K ? "4K" : "HD") {
                    guard !switching else { return }
                    switching = true
                    let next: CameraControls.VideoQuality = controls.videoQuality == .uhd4K ? .hd1080 : .uhd4K
                    controls.videoQuality = next; controls.saveChoices()
                    Task { await camera.setVideoQuality(next); switching = false }
                }
                .disabled(recording || switching)
            }
            if controls.lens == .back && controls.stops.count > 1 { lensButtons }
            tool("Brightness", "sun.max", on: panel == .brightness || controls.brightness != 0) { panel = panel == .brightness ? .none : .brightness }
                .disabled(controls.manual)
            tool("Manual", "slider.horizontal.3", on: controls.manual) {
                if controls.manual { panel = panel == .manual ? .none : .manual }
                else { controls.manual = true; controls.locked = false; panel = .manual; applyManual() }
            }
            .disabled(!controls.canManualExposure)
            if controls.manual || controls.locked || controls.brightness != 0 {
                tool("Auto", "a.circle") {
                    controls.manual = false; controls.locked = false; controls.brightness = 0; panel = .none
                    camera.resetAutomatic()
                    onReset()
                }
            }
        }
    }

    /// Build 28: a small round button, icon only (or a short word such as 4K), turned upright when the phone is sideways.
    private func tool(_ label: String, _ icon: String, on: Bool = false, text: String? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let text { Text(text).font(.system(size: 11, weight: .heavy)).minimumScaleFactor(0.7) }
                else { Image(systemName: icon).font(.system(size: 15, weight: .semibold)) }
            }
            .foregroundStyle(on ? Color.yellow : Color.white)
            .rotationEffect(.degrees(iconAngle))
            .frame(width: 32, height: 32)
            .background(Color.black.opacity(0.5), in: Circle())
        }
        .accessibilityLabel(label)
    }

    private var brightnessPanel: some View {
        sliderRow("Brightness", String(format: "%+.1f", controls.brightness),
                  value: Binding(get: { Double(controls.brightness) }, set: { controls.brightness = Float($0); camera.setBrightness(Float($0)) }),
                  range: Double(controls.minBrightness)...Double(controls.maxBrightness))
    }

    private var manualPanel: some View {
        VStack(spacing: 8) {
            // Shutter time on a log scale, so 1/30 to 1/8000 is spread evenly along the slider.
            sliderRow("Shutter", CameraControls.shutterLabel(controls.shutter),
                      value: Binding(get: { log(controls.shutter) }, set: { controls.shutter = exp($0); applyManual() }),
                      range: log(controls.shortestShutter)...log(max(controls.longestShutter, controls.shortestShutter * 1.01)))
            sliderRow("ISO", "\(Int(controls.iso))",
                      value: Binding(get: { log(Double(controls.iso)) }, set: { controls.iso = Float(exp($0)); applyManual() }),
                      range: log(Double(controls.minISO))...log(Double(max(controls.maxISO, controls.minISO + 1))))
            if controls.canManualFocus {
                sliderRow("Focus", controls.focus < 0.05 ? "close" : (controls.focus > 0.95 ? "far" : String(format: "%.2f", controls.focus)),
                          value: Binding(get: { Double(controls.focus) }, set: { controls.focus = Float($0); camera.setManualFocus(Float($0)) }),
                          range: 0...1)
            }
        }
    }

    private func applyManual() { camera.setManualExposure(seconds: controls.shutter, iso: controls.iso) }

    private func sliderRow(_ name: String, _ shown: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(name).font(.caption2.weight(.semibold)).frame(width: 64, alignment: .leading)
            Slider(value: value, in: range).tint(.yellow).controlSize(.mini)
            Text(shown).font(.caption2.monospacedDigit()).frame(width: 56, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 2)
        .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}
