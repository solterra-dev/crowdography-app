import SwiftUI

struct CameraScreen: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var recorder: Recorder
    @ObservedObject var queue: UploadQueue
    @State private var showPicker = false
    @State private var showUploads = false
    @State private var startProblem: String?
    /// Build 27: where the person tapped to focus, shown for a moment; `held` when they pressed and held.
    @State private var focusMark: (point: CGPoint, held: Bool, id: UUID)?
    @State private var pinchStart: CGFloat = 1
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            CameraPreview(session: recorder.camera.session, onFocus: { devicePoint, screenPoint, hold in
                let c = recorder.camera.controls
                if c.manual { return }   // manual mode: focus and exposure are set by the sliders
                recorder.camera.focus(at: devicePoint, lock: hold)
                c.locked = hold
                let mark = (screenPoint, hold, UUID()); focusMark = mark
                DispatchQueue.main.asyncAfter(deadline: .now() + (hold ? 2.5 : 1.2)) { if focusMark?.id == mark.2 { focusMark = nil } }
            }, onPinch: { scale, began in
                let c = recorder.camera.controls
                if began { pinchStart = c.zoom }
                let z = min(max(pinchStart * scale, c.minZoom), c.maxZoom)
                c.zoom = z
                recorder.camera.setZoom(z, smooth: false)
            })
            .ignoresSafeArea()
            if let m = focusMark {
                FocusMarkView(held: m.held).position(m.point).ignoresSafeArea().allowsHitTesting(false)
            }
            VStack(spacing: 10) {
                topBar
                filmingIntoBar
                Spacer()
                if let p = startProblem { banner(p) }
                if let p = recorder.problem { banner(p) }
                if let n = model.notice { banner(n).onTapGesture { model.notice = nil } }
                bottomBar
            }
            .padding()
        }
        .task { startProblem = await model.startCamera() }   // the camera starts when this screen opens, not when the app does
        .sheet(isPresented: $showPicker) { GroupPickerSheet().environmentObject(model) }
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in model.checkGroupEnded() }
        .onChange(of: recorder.isRecording) { _, on in if !on { model.checkGroupEnded() } }
        .onAppear { model.checkGroupEnded() }
        .sheet(isPresented: $showUploads) { UploadsView(queue: queue, author: model.authorName).environmentObject(model) }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.subheadline.weight(.bold))
                    .padding(10).background(.ultraThinMaterial, in: Circle())
            }
            .disabled(recorder.isRecording)   // stop filming before leaving the camera
            .accessibilityLabel("Close the camera")
            Spacer()
            if recorder.isRecording, let start = recorder.pieceStartedAt {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    // Jeff 2026-11-30: the recording timer says where this footage is going.
                    Text(([recorder.pieceNo > 1 ? "Part \(recorder.pieceNo)" : nil, Self.clock(ctx.date.timeIntervalSince(start)), model.gatheringName ?? "Your footage only"] as [String?]).compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline.monospacedDigit()).lineLimit(1).padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.red.opacity(0.85), in: Capsule())
                }
            }
            Button { showUploads = true } label: {
                Label("\(queue.pendingCount)", systemImage: queue.pendingCount == 0 ? "checkmark.seal" : "arrow.up.circle")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8).background(.ultraThinMaterial, in: Capsule())
            }
        }
    }

    /// Jeff 2026-11-30: always says what you are filming into. Purple with the group's name and end time, or gray for your
    /// footage only. Tap it to change; it cannot be changed during a recording, so a recording stays in one place.
    private var filmingIntoBar: some View {
        let inGroup = model.gatheringName != nil
        return Button { showPicker = true } label: {
            HStack(spacing: 10) {
                Image(systemName: inGroup ? "person.3.fill" : "person.fill").font(.body)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Filming into").font(.caption2).opacity(0.85)
                    Text(model.gatheringName ?? "Your footage only").font(.headline).lineLimit(1)
                }
                Spacer(minLength: 8)
                if inGroup, let end = model.currentGroupEndsAt {
                    Text("ends " + end.formatted(date: Calendar.current.isDateInToday(end) ? .omitted : .abbreviated, time: .shortened))
                        .font(.caption).opacity(0.85)
                }
                Image(systemName: "chevron.down").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(inGroup ? Color.white : Color.black)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(inGroup ? Color(red: 0.325, green: 0.290, blue: 0.718) : Color(red: 0.827, green: 0.820, blue: 0.780), in: RoundedRectangle(cornerRadius: 12))
        }
        .disabled(recorder.isRecording)
        .accessibilityLabel(inGroup ? "Filming into \(model.gatheringName ?? ""). Change" : "Filming into your footage only. Change")
    }

    private var bottomBar: some View {
        VStack(spacing: 16) {
            CameraControlsView(controls: recorder.camera.controls, camera: recorder.camera, recording: recorder.isRecording, photoMode: recorder.mode == .photo)
            Picker("Mode", selection: $recorder.mode) {
                Text("Video").tag(Recorder.Mode.video)
                Text("Photo").tag(Recorder.Mode.photo)
            }
            .pickerStyle(.segmented).frame(width: 200).disabled(recorder.isRecording)
            Button {
                if recorder.mode == .video { recorder.toggleRecording() } else { recorder.takePhoto() }
            } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 5).frame(width: 78, height: 78)
                    if recorder.mode == .video {
                        RoundedRectangle(cornerRadius: recorder.isRecording ? 6 : 31)
                            .fill(.red).frame(width: recorder.isRecording ? 30 : 62, height: recorder.isRecording ? 30 : 62)
                    } else {
                        Circle().fill(.white).frame(width: 62, height: 62)
                    }
                }
            }
            .accessibilityLabel(recorder.mode == .video ? (recorder.isRecording ? "Stop filming" : "Start filming") : "Take photo")
        }
    }

    /// Build 27: the yellow square where the camera focuses; with a padlock label when focus and exposure are held.
    private struct FocusMarkView: View {
        let held: Bool
        var body: some View {
            VStack(spacing: 4) {
                if held { Text("Focus and exposure held").font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 3).background(.yellow, in: Capsule()).foregroundStyle(.black) }
                RoundedRectangle(cornerRadius: 4).stroke(.yellow, lineWidth: 1.5).frame(width: 74, height: 74)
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
