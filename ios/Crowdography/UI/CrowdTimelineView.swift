import MapKit
import SwiftUI

/// Build 29 (Jeff 2026-12-01, Azel's design): one crowd. Timeline: its moments, newest first, each with its time, name and
/// angles. Map: where each clip was filmed. Invite shares the crowd's code. Open camera films into this crowd.
/// Tapping a picture opens that clip with everything filmed at the same time listed under it.
struct CrowdTimelineView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let summary: GroupSummary
    let appModel: AppModel
    @State private var clips: [GroupClip] = []
    @State private var crowd: GroupSummary?
    @State private var loaded = false
    @State private var problem: String?
    @State private var place: TimeZoneBook.Place?
    @State private var showMap = false
    @State private var open: OpenClip?
    @State private var showCamera = false

    struct OpenClip: Identifiable, Hashable { let id: String }

    init(summary: GroupSummary, model: AppModel) { self.summary = summary; self.appModel = model }

    private var info: GroupSummary { crowd ?? summary }
    private var moments: [CrowdMoment] { CrowdMoments.build(clips) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    topRow
                    Text(info.name).font(.system(size: 40, weight: .heavy)).foregroundStyle(Theme.ink).lineLimit(2).minimumScaleFactor(0.6)
                    HStack(spacing: 8) {
                        if info.isLive { HappeningNowBadge().scaleEffect(0.85, anchor: .leading) }
                        Text(subtitle).font(.title3).foregroundStyle(Theme.soft).lineLimit(1)
                    }
                    tabs
                    if let problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
                    if !loaded { ProgressView().frame(maxWidth: .infinity).padding(.top, 30) }
                    if showMap { mapTab } else { timeline }
                }
                .padding(.horizontal, 22).padding(.bottom, 24)
            }
            .refreshable { await load() }
            if info.isLive { openCamera }
        }
        .background(Theme.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $open) { o in
            GroupWatchView(summary: info, model: appModel, startClipId: o.id).environmentObject(model).preferredColorScheme(.dark)
        }
        .fullScreenCover(isPresented: $showCamera, onDismiss: { model.closeCamera(); Task { await load() } }) {
            CameraScreen(recorder: model.recorder, queue: model.queue).environmentObject(model)
        }
        .task { await load() }
    }

    /// "Dec 1 · Kalilangan, Bukidnon".
    private var subtitle: String {
        [info.startsAt.formatted(.dateTime.month(.abbreviated).day()), place?.name].compactMap { $0 }.joined(separator: " · ")
    }

    private var topRow: some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "arrow.left").font(.title2.weight(.medium)).foregroundStyle(Theme.ink) }
                .accessibilityLabel("Back")
            Spacer()
            if let code = info.joinCode {
                ShareLink(item: Self.inviteText(name: info.name, code: code)) {
                    Text("Invite").font(.headline).foregroundStyle(Theme.ink).padding(.horizontal, 20).padding(.vertical, 9)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.tan, lineWidth: 2))
                }
                .accessibilityLabel("Invite people to this crowd")
            }
        }
        .padding(.top, 8)
    }

    /// The message the Invite button shares. Jeff 2026-12-01: a link plus the code. The link page is not live yet, so
    /// only the code goes out until Config.inviteLinkBase is set.
    static func inviteText(name: String, code: String) -> String {
        if let base = Config.inviteLinkBase {
            return "Join my crowd \"\(name)\" on Crowdography: \(base)\(code)\nOr open Crowdography, tap Join with code and enter \(code)."
        }
        return "Join my crowd \"\(name)\" on Crowdography. Open the app, tap Join with code and enter \(code)."
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            tabButton("Timeline", on: !showMap) { showMap = false }
            tabButton("Map", on: showMap) { showMap = true }
        }
    }

    private func tabButton(_ label: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Text(label).font(.title3.weight(on ? .semibold : .regular)).foregroundStyle(on ? Theme.ink : Theme.soft)
                Rectangle().fill(on ? Theme.red : Theme.soft.opacity(0.4)).frame(height: on ? 4 : 1)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var timeline: some View {
        if loaded && clips.isEmpty && problem == nil {
            Text(info.isLive ? "Nothing filmed yet. Open the camera to film the first angle." : "Nothing was filmed in this crowd.")
                .font(.subheadline).foregroundStyle(Theme.soft).padding(.top, 8)
        }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(moments.enumerated()), id: \.element.id) { i, m in
                momentRow(m, last: i == moments.count - 1)
            }
        }
    }

    private func momentRow(_ m: CrowdMoment, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 0) {
                Circle().fill(Theme.red).frame(width: 16, height: 16).overlay(Circle().stroke(.white, lineWidth: 2)).padding(.top, 6)
                if !last { Rectangle().fill(Theme.tan).frame(width: 3).frame(maxHeight: .infinity) }
            }
            .frame(width: 18)
            VStack(alignment: .leading, spacing: 6) {
                Text(timeLabel(m.startMs)).font(.title2.weight(.bold)).foregroundStyle(Theme.ink)
                HStack(spacing: 6) {
                    Text(m.subtitle).font(.headline.weight(.regular)).foregroundStyle(Theme.ink)
                    if m.nameIsAI { Image(systemName: "sparkles").font(.caption).foregroundStyle(Theme.tan).accessibilityLabel("Named by the phone") }
                }
                thumbs(m).padding(.bottom, 22)
            }
        }
    }

    /// One big picture and up to two small ones stacked beside it, as in Azel's design.
    @ViewBuilder private func thumbs(_ m: CrowdMoment) -> some View {
        let shown = Array(m.clips.prefix(3))
        if shown.count == 1 {
            thumb(shown[0]).frame(height: 190)
        } else {
            HStack(spacing: 6) {
                thumb(shown[0])
                VStack(spacing: 6) { ForEach(shown.dropFirst()) { thumb($0) } }
                    .frame(width: 140)
            }
            .frame(height: 220)
        }
    }

    private func thumb(_ c: GroupClip) -> some View {
        Button { open = OpenClip(id: c.id) } label: {
            ClipThumb(clip: c, second: min(2, c.seconds)).frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(alignment: .bottomLeading) {
                    if c.isVideo {
                        Text(c.lengthLabel).font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.55), in: Capsule()).padding(8)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(c.isVideo ? "Video" : "Photo") by \(c.filmedBy ?? "someone"), \(timeLabel(c.startMs))")
    }

    private var mapTab: some View {
        let spots = clips.filter { $0.lat != nil && $0.lng != nil }
        return VStack(alignment: .leading, spacing: 8) {
            if spots.isEmpty && loaded {
                Text("No clip in this crowd has a place yet.").font(.subheadline).foregroundStyle(Theme.soft)
            } else {
                Map(initialPosition: .automatic, interactionModes: [.pan, .zoom]) {
                    ForEach(spots) { c in
                        Annotation(c.filmedBy ?? "Someone", coordinate: CLLocationCoordinate2D(latitude: c.lat!, longitude: c.lng!)) {
                            Button { open = OpenClip(id: c.id) } label: {
                                Text(Initials.of(c.filmedBy)).font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                                    .frame(width: 30, height: 30).background(Theme.red, in: Circle()).overlay(Circle().stroke(.white, lineWidth: 2))
                            }
                        }
                        .annotationTitles(.hidden)
                    }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .frame(height: 420).clipShape(RoundedRectangle(cornerRadius: 18))
                Text("Tap a camera to watch what it filmed.").font(.footnote).foregroundStyle(Theme.soft)
            }
        }
    }

    private var openCamera: some View {
        Button {
            model.useGroup(info); showCamera = true
        } label: {
            Label("Open camera", systemImage: "camera").font(.title3.weight(.semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 18).background(Theme.red, in: RoundedRectangle(cornerRadius: 18))
        }
        .padding(.horizontal, 22).padding(.vertical, 10)
        .background(Theme.paper)
        .accessibilityLabel("Open the camera and film into \(info.name)")
    }

    /// "5:19 PM" in the time zone where the crowd filmed (Jeff 2026-11-26), the phone's own zone until that is known.
    private func timeLabel(_ ms: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "h:mm a"; f.timeZone = place?.zone ?? .current
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    private func load() async {
        do {
            let r = try await appModel.groupFootage(summary.id)
            if let g = r.group { crowd = g }
            clips = r.clips; problem = nil
        } catch { problem = error.localizedDescription }
        loaded = true
        if place == nil, let c = clips.first(where: { $0.lat != nil }), let la = c.lat, let lo = c.lng {
            place = await TimeZoneBook.shared.place(lat: la, lng: lo)
        } else if place == nil, let la = info.lat, let lo = info.lng {
            place = await TimeZoneBook.shared.place(lat: la, lng: lo)
        }
    }
}
