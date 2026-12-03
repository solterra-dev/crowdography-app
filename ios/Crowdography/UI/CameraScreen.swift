import SwiftUI

struct CameraScreen: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var recorder: Recorder
    @ObservedObject var queue: UploadQueue
    @State private var showPicker = false
    @State private var startProblem: String?
    /// Build 28 (Jeff 2026-12-01): where the camera is focusing. Nil means the middle of the picture. A tap moves it, and it
    /// stays there until the next tap; `held` when focus and exposure are held (press and hold).
    @State private var focusPoint: CGPoint?
    @State private var focusHeld = false
    @State private var pinchStart: CGFloat = 1
    @StateObject private var level = MotionLevel()
    /// Turns the buttons upright when the phone is held sideways (build 28).
    private var iconAngle: Double { -level.quadrant }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            CameraPreview(session: recorder.camera.session, onFocus: { devicePoint, screenPoint, hold in
                let c = recorder.camera.controls
                if c.manual { return }   // manual mode: focus and exposure are set by the sliders
                recorder.camera.focus(at: devicePoint, lock: hold)
                c.locked = hold
                focusPoint = screenPoint; focusHeld = hold
            }, onPinch: { scale, began in
                let c = recorder.camera.controls
                if began { pinchStart = c.zoom }
                let z = min(max(pinchStart * scale, c.minZoom), c.maxZoom)
                c.zoom = z
                recorder.camera.setZoom(z, smooth: false)
            })
            .ignoresSafeArea()
            ThirdsGrid().ignoresSafeArea()
            LevelLine(level: level)
            CrosshairLayer(controls: recorder.camera.controls, point: focusPoint, held: focusHeld).ignoresSafeArea()
            VStack(spacing: 8) {
                topBar
                Spacer()
                if let p = startProblem { banner(p) }
                if let p = recorder.problem { banner(p) }
                if let n = model.notice { banner(n).onTapGesture { model.notice = nil } }
                bottomBar
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
        }
        .onAppear { level.start() }
        .onDisappear { level.stop() }
        .animation(.easeInOut(duration: 0.25), value: level.quadrant)
        .task { startProblem = await model.startCamera() }   // the camera starts when this screen opens, not when the app does
        .sheet(isPresented: $showPicker) { GroupPickerSheet().environmentObject(model) }
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in model.checkGroupEnded() }
        .onChange(of: recorder.isRecording) { _, on in if !on { model.checkGroupEnded() } }
        .onAppear { model.checkGroupEnded() }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.subheadline.weight(.bold))
                    .padding(10).background(.ultraThinMaterial, in: Circle())
            }
            .disabled(recorder.isRecording)   // stop filming before leaving the camera
            .accessibilityLabel("Close the camera")
            Spacer(minLength: 6)
            if !recorder.isRecording { filmingIntoBar }   // build 28: in the top row, only as wide as it needs
            if recorder.isRecording, let start = recorder.pieceStartedAt {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    // Jeff 2026-11-30: the recording timer says where this footage is going.
                    Text(([recorder.pieceNo > 1 ? "Part \(recorder.pieceNo)" : nil, Self.clock(ctx.date.timeIntervalSince(start)), model.gatheringName ?? "Your footage only"] as [String?]).compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline.monospacedDigit()).lineLimit(1).padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.red.opacity(0.85), in: Capsule())
                }
            }
            Spacer(minLength: 6)
            // Build 44: shows how many clips are still uploading; nothing to tap now that the uploads screen is gone.
            Label("\(queue.pendingCount)", systemImage: queue.pendingCount == 0 ? "checkmark.seal" : "arrow.up.circle")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 8).background(.ultraThinMaterial, in: Capsule())
                .accessibilityLabel(queue.pendingCount == 0 ? "All clips uploaded" : "\(queue.pendingCount) clips still uploading")
        }
    }

    /// Jeff 2026-11-30: always says what you are filming into. Purple with the group's name and end time, or gray for your
    /// footage only. Tap it to change; it cannot be changed during a recording, so a recording stays in one place.
    private var filmingIntoBar: some View {
        let inGroup = model.gatheringName != nil
        return Button { showPicker = true } label: {
            HStack(spacing: 6) {
                Image(systemName: inGroup ? "person.3.fill" : "person.fill").font(.caption)
                VStack(alignment: .leading, spacing: 0) {
                    Text(inGroup ? (model.currentGroupEndsAt.map { "Filming into · ends " + $0.formatted(date: Calendar.current.isDateInToday($0) ? .omitted : .abbreviated, time: .shortened) } ?? "Filming into") : "Filming into")
                        .font(.system(size: 10)).opacity(0.85).lineLimit(1)
                    Text(model.gatheringName ?? "Your footage only").font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
            }
            .foregroundStyle(inGroup ? Color.white : Color.black)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(inGroup ? Color(red: 0.325, green: 0.290, blue: 0.718) : Color(red: 0.827, green: 0.820, blue: 0.780), in: Capsule())
        }
        .disabled(recorder.isRecording)
        .accessibilityLabel(inGroup ? "Filming into \(model.gatheringName ?? ""). Change" : "Filming into your footage only. Change")
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            CameraControlsView(controls: recorder.camera.controls, camera: recorder.camera, recording: recorder.isRecording, photoMode: recorder.mode == .photo,
                               iconAngle: iconAngle, onReset: { focusPoint = nil; focusHeld = false })
            HStack {
                modeSwitch.frame(maxWidth: .infinity, alignment: .leading)
                shutter
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            }
        }
    }

    /// Build 28: Video or Photo, small, beside the shutter button.
    private var modeSwitch: some View {
        VStack(spacing: 4) {
            ForEach([Recorder.Mode.video, .photo], id: \.self) { m in
                Button { recorder.mode = m } label: {
                    Text(m == .video ? "VIDEO" : "PHOTO").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(recorder.mode == m ? Color.yellow : Color.white)
                        .rotationEffect(.degrees(iconAngle))
                        .frame(width: 64, height: 26)
                        .background(Color.black.opacity(recorder.mode == m ? 0.6 : 0.35), in: Capsule())
                }
            }
        }
        .disabled(recorder.isRecording)
    }

    private var shutter: some View {
        Group {
            Button {
                if recorder.mode == .video { recorder.toggleRecording() } else { recorder.takePhoto() }
            } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 66, height: 66)
                    if recorder.mode == .video {
                        RoundedRectangle(cornerRadius: recorder.isRecording ? 5 : 26)
                            .fill(.red).frame(width: recorder.isRecording ? 26 : 52, height: recorder.isRecording ? 26 : 52)
                    } else {
                        Circle().fill(.white).frame(width: 52, height: 52)
                    }
                }
            }
            .accessibilityLabel(recorder.mode == .video ? (recorder.isRecording ? "Stop filming" : "Start filming") : "Take photo")
        }
    }

    /// Build 28: the cross hairs, hidden in manual mode, where focus is set by the slider instead.
    private struct CrosshairLayer: View {
        @ObservedObject var controls: CameraControls
        let point: CGPoint?
        let held: Bool
        var body: some View {
            GeometryReader { geo in
                if !controls.manual {
                    FocusCrosshair(held: held).position(point ?? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2))
                }
            }
        }
    }

    private func banner(_ text: String) -> some View {
        Text(text).font(.footnote).padding(10).frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
    }

    static func clock(_ s: Double) -> String {
        let t = max(0, Int(s)); return String(format: "%d:%02d", t / 60, t % 60)
    }
}
