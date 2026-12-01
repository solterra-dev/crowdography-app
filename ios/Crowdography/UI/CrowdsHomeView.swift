import SwiftUI

/// Build 29 (Jeff 2026-12-01, Azel's design): after the splash screen, "Your crowds". The crowd happening now (or the most
/// recent) is featured at the top, then every crowd, then your clips that are in no crowd ("Untagged clips"). Two tabs at
/// the bottom: Crowds and Capture. No uploads tab: each clip shows its own state, and the uploads list is under your profile.
struct CrowdsHomeView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var library: FootageLibrary
    @ObservedObject var queue: UploadQueue
    @State private var crowds: [GroupSummary] = []
    @State private var moments: [GroupSummary] = []
    @State private var loaded = false
    @State private var problem: String?
    @State private var places: [String: String] = [:]
    @State private var showCamera = false
    @State private var showStart = false
    @State private var showJoin = false
    @State private var showUploads = false
    @State private var showProfile = false
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    Text("Your crowds").font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.ink)
                    actions
                    if queue.pendingCount > 0 { uploadingBar }
                    if let problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
                    if !loaded { ProgressView().frame(maxWidth: .infinity).padding(.top, 40) }
                    if let first = featured {
                        NavigationLink(value: first) { FeaturedCrowdCard(crowd: first, place: place(first)) }.buttonStyle(.plain)
                    }
                    ForEach(rest) { c in
                        NavigationLink(value: c) { CrowdRow(crowd: c, place: place(c)) }.buttonStyle(.plain)
                    }
                    if loaded && crowds.isEmpty && moments.isEmpty && problem == nil {
                        Text("No crowds yet. Start one and share its code, or join one with a code someone sent you.")
                            .font(.subheadline).foregroundStyle(Theme.soft).padding(.vertical, 8)
                    }
                    untagged
                }
                .padding(.horizontal, 18).padding(.bottom, 110)
            }
            .background(Theme.paper.ignoresSafeArea())
            .refreshable { await load() }
            .navigationDestination(for: GroupSummary.self) { CrowdTimelineView(summary: $0, model: model) }
            .navigationDestination(for: String.self) { _ in UntaggedClipsView(library: library, queue: queue) }
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) { tabBar }
        }
        .preferredColorScheme(.light)
        .task { await load(); await library.reload() }
        .onChange(of: queue.pendingCount) { _, _ in Task { await library.reload(); await load() } }
        .fullScreenCover(isPresented: $showCamera, onDismiss: { model.closeCamera(); Task { await library.reload(); await load() } }) {
            CameraScreen(recorder: model.recorder, queue: model.queue).environmentObject(model)
        }
        .sheet(isPresented: $showStart, onDismiss: { Task { await load() } }) { StartGroupSheet().environmentObject(model) }
        .sheet(isPresented: $showJoin, onDismiss: { Task { await load() } }) { JoinSheet().environmentObject(model) }
        .sheet(isPresented: $showUploads) { UploadsView(queue: queue, author: model.authorName).environmentObject(model) }
        .sheet(isPresented: $showProfile) { ProfileSheet(showUploads: $showUploads).environmentObject(model) }
    }

    /// The crowd happening now, or else the most recent one, is shown large.
    private var all: [GroupSummary] { crowds + moments }
    private var featured: GroupSummary? { all.first(where: \.isLive) ?? all.first }
    private var rest: [GroupSummary] { all.filter { $0.id != featured?.id } }

    private var header: some View {
        HStack {
            Image("LaunchMark").resizable().scaledToFit().frame(width: 34, height: 34).accessibilityLabel("Crowdography")
            Spacer()
            Button { showProfile = true } label: {
                Text(Initials.of(model.authorName)).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44).background(Theme.tan.opacity(0.6), in: Circle())
            }
            .accessibilityLabel("Your profile")
        }
        .padding(.top, 6)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button { showStart = true } label: {
                Label("Start a crowd", systemImage: "plus").font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 14).background(Theme.red, in: RoundedRectangle(cornerRadius: 14))
            }
            Button { showJoin = true } label: {
                Text("Join with code").font(.headline).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.tan, lineWidth: 2))
            }
        }
    }

    private var uploadingBar: some View {
        Button { showUploads = true } label: {
            HStack(spacing: 10) {
                ProgressView()
                Text(queue.pendingCount == 1 ? "1 clip is uploading or being checked" : "\(queue.pendingCount) clips are uploading or being checked").font(.footnote)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote)
            }
            .foregroundStyle(Theme.ink).padding(12).background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    /// Clips in no crowd. Jeff 2026-12-01: "any clips that are not assigned to an event are grouped into Untagged clips".
    @ViewBuilder private var untagged: some View {
        let items = library.items.filter { $0.gatheringName == nil }
        if !items.isEmpty {
            NavigationLink(value: "untagged") {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12).fill(Theme.night)
                        Image(systemName: "rectangle.stack").font(.title2).foregroundStyle(.white.opacity(0.7))
                    }
                    .frame(width: 96, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Untagged clips").font(.title3.weight(.bold)).foregroundStyle(Theme.ink)
                        Text("\(items.count) \(items.count == 1 ? "clip" : "clips") in no crowd").font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.soft)
                }
                .padding(12).background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.black.opacity(0.06)))
            }
            .buttonStyle(.plain)
        }
    }

    private var tabBar: some View {
        HStack {
            tab("Crowds", "calendar", on: true) { path = NavigationPath() }
            tab("Capture", "camera", on: false) { showCamera = true }
        }
        .padding(.top, 10).padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background(Rectangle().fill(Theme.paper).shadow(color: .black.opacity(0.08), radius: 6, y: -2).ignoresSafeArea(edges: .bottom))
    }

    private func tab(_ label: String, _ icon: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 22))
                Text(label).font(.caption.weight(.semibold))
            }
            .foregroundStyle(on ? Theme.red : Theme.tan)
            .frame(maxWidth: .infinity)
        }
    }

    private func place(_ c: GroupSummary) -> String? { places[c.id] }

    private func load() async {
        do {
            crowds = try await model.myGroups(); problem = nil
        } catch { problem = error.localizedDescription }
        if (try? await model.nearbySharing()) == true { moments = (try? await model.myMoments()) ?? [] } else { moments = [] }
        loaded = true
        for c in all where places[c.id] == nil {
            guard let la = c.lat, let lo = c.lng else { continue }
            if let p = await TimeZoneBook.shared.place(lat: la, lng: lo) { places[c.id] = p.name }
        }
    }
}

/// The big card at the top (Azel's design): picture, "Happening now" while the crowd is open, name, place, date and how many filmed.
struct FeaturedCrowdCard: View {
    let crowd: GroupSummary
    let place: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CrowdCover(photo: crowd.coverPhotoURL, strip: crowd.coverStripURL, key: crowd.id)
                .frame(height: 230).frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) { if crowd.isLive { HappeningNowBadge().padding(12) } }
            VStack(alignment: .leading, spacing: 4) {
                Text(crowd.name).font(.system(size: 28, weight: .bold)).foregroundStyle(.white).lineLimit(2)
                if let place { Text(place).font(.headline.weight(.regular)).foregroundStyle(.white.opacity(0.75)).lineLimit(1) }
                Text(CrowdRow.detail(crowd)).font(.headline.weight(.regular)).foregroundStyle(.white.opacity(0.9))
            }
            .padding(.horizontal, 22).padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.night)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }
}

struct HappeningNowBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.red).frame(width: 12, height: 12)
            Text("Happening now").font(.subheadline.weight(.bold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 12).padding(.vertical, 7).background(Color.black.opacity(0.75), in: Capsule())
    }
}

/// A row in the list: picture, name, place, date and how many filmed.
struct CrowdRow: View {
    let crowd: GroupSummary
    let place: String?
    var body: some View {
        HStack(spacing: 14) {
            CrowdCover(photo: crowd.coverPhotoURL, strip: crowd.coverStripURL, key: crowd.id)
                .frame(width: 150, height: 100).clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(crowd.name).font(.title3.weight(.bold)).foregroundStyle(Theme.ink).lineLimit(2)
                    if crowd.isLive { Circle().fill(Theme.red).frame(width: 9, height: 9).accessibilityLabel("Happening now") }
                }
                if let place { Text(place).font(.subheadline).foregroundStyle(Theme.soft).lineLimit(1) }
                Text(Self.detail(crowd)).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.85))
                if crowd.isMoment { Text("Filmed nearby").font(.caption2.weight(.semibold)).foregroundStyle(Theme.tan) }
            }
            Spacer(minLength: 0)
        }
        .padding(12).background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.black.opacity(0.06)))
    }

    /// "Dec 1 · 12 in this crowd".
    static func detail(_ c: GroupSummary) -> String {
        let day = c.startsAt.formatted(.dateTime.month(.abbreviated).day())
        let n = c.phoneCount
        return n == 0 ? "\(day) · nothing filmed yet" : "\(day) · \(n) in this crowd"
    }
}

/// Your profile (build 29): your name, the uploads from this phone, sharing with people filming nearby, and sign out.
struct ProfileSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Binding var showUploads: Bool
    @State private var sharing: Bool?
    @State private var askSignOut = false
    @State private var signOutProblem: String?

    var body: some View {
        NavigationStack {
            List {
                Section { Text(model.authorName ?? "Your account").font(.headline) }
                Section {
                    Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showUploads = true } } label: {
                        Label("Uploads from this phone", systemImage: "arrow.up.circle")
                    }
                }
                Section {
                    Toggle("Share with others filming nearby", isOn: Binding(get: { sharing ?? false }, set: { on in Task { sharing = try? await model.nearbySharing(set: on) } }))
                        .disabled(sharing == nil)
                } footer: {
                    Text("When this is on, people who film near you at the same time outside a crowd can watch your clips from then, with your name, where you were and which way you filmed, and you can watch theirs. Anyone who has it off is never shown.")
                }
                Section {
                    Button(role: .destructive) { askSignOut = true } label: { Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right") }
                }
            }
            .navigationTitle("Profile")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { sharing = try? await model.nearbySharing() }
            .confirmationDialog("Sign out of Crowdography on this phone?", isPresented: $askSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { Task { signOutProblem = await model.signOut(); if signOutProblem == nil { dismiss() } } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Your footage stays in your account. Log in again to see it and keep filming.") }
            .alert("Can't sign out yet", isPresented: Binding(get: { signOutProblem != nil }, set: { if !$0 { signOutProblem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(signOutProblem ?? "") }
        }
    }
}
