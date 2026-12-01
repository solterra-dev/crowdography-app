import SwiftUI

/// The first screen after logging in (Jeff 2026-11-25: the app opened the camera at once and had nothing to see past content).
/// Shows the account's footage, newest first. The camera opens only when the person taps Film.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var library: FootageLibrary
    @ObservedObject var queue: UploadQueue
    @State private var showCamera = false
    @State private var showGroups = false
    @State private var showUploads = false
    @State private var viewing: FootageItem?
    @State private var askSignOut = false
    @State private var signOutProblem: String?
    /// Place names and time zones looked up so far (build 24: footage grouped by day and by place).
    @State private var places: [String: TimeZoneBook.Place] = [:]

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 2)]
    /// Build 29: the same grid, showing only your clips in no crowd ("Untagged clips"), opened from the crowds screen.
    var untaggedOnly = false
    private var shown: [FootageItem] { untaggedOnly ? library.items.filter { $0.gatheringName == nil } : library.items }

    var body: some View {
        Group { if untaggedOnly { page } else { NavigationStack { page } } }
        .task { await library.reload() }
        .onChange(of: queue.pendingCount) { _, _ in Task { await library.reload() } }   // a clip just finished its check
        .fullScreenCover(isPresented: $showCamera, onDismiss: { model.closeCamera(); Task { await library.reload() } }) {
            CameraScreen(recorder: model.recorder, queue: model.queue).environmentObject(model)
        }
        .sheet(item: $viewing) { FootageViewer(item: $0, library: library) }
        .sheet(isPresented: $showGroups) { GroupsView().environmentObject(model) }
        .sheet(isPresented: $showUploads) { UploadsView(queue: queue, author: model.authorName).environmentObject(model) }
        .confirmationDialog("Sign out of Crowdography on this phone?", isPresented: $askSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { signOutProblem = await model.signOut() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your footage stays in your account. Log in again to see it and keep filming.")
        }
        .alert("Can't sign out yet", isPresented: Binding(get: { signOutProblem != nil }, set: { if !$0 { signOutProblem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(signOutProblem ?? "")
        }
    }

    private var page: some View {
            ScrollView {
                VStack(spacing: 12) {
                    if queue.pendingCount > 0 { uploadingBar }
                    if let problem = library.problem {
                        Text(problem).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center).padding(.horizontal)
                    }
                    if !shown.isEmpty {
                        LazyVGrid(columns: columns, spacing: 2, pinnedViews: [.sectionHeaders]) {
                            ForEach(FootageSections.group(shown, zoneFor: { k in k.flatMap { places[$0]?.zone } })) { s in
                                Section { ForEach(s.items) { tile($0) } } header: { sectionHeader(s) }
                            }
                        }
                        .task(id: library.items.count) { await lookUpPlaces() }
                    } else if !library.loadedOnce {
                        ProgressView().padding(.top, 80)
                    } else if library.problem == nil {
                        ContentUnavailableView("Nothing filmed yet", systemImage: "video",
                                               description: Text("Tap Film to record your first verified video or photo."))
                            .padding(.top, 40)
                    }
                }
                .padding(.bottom, 96)
            }
            .refreshable { await library.reload() }
            .navigationTitle(untaggedOnly ? "Untagged clips" : "Your footage")
            .toolbar { if !untaggedOnly {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showGroups = true } label: { Label("Groups", systemImage: "person.3") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Section(model.authorName ?? "Account") {
                            Button { showUploads = true } label: { Label("Uploads from this phone", systemImage: "arrow.up.circle") }
                        }
                        Section {
                            Button(role: .destructive) { askSignOut = true } label: { Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right") }
                        }
                    } label: {
                        Image(systemName: "person.crop.circle").font(.title3)
                    }
                    .accessibilityLabel("Account")
                }
            } }
            .overlay(alignment: .bottom) { if !untaggedOnly { filmButton } }
    }

    private func sectionHeader(_ s: FootageSection) -> some View {
        HStack(spacing: 6) {
            Text(FootageSections.dayTitle(s)).font(.subheadline.weight(.semibold))
            if let k = s.placeKey {
                Text("·").foregroundStyle(.secondary)
                Label(places[k]?.name ?? "Finding the place…", systemImage: "mappin.and.ellipse").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text("· Place unknown").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .foregroundStyle(.white)   // build 29: white on the dark bar in light mode too
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.black.opacity(0.85))
    }

    /// Looks up each place once (a town or so apart), for its name and time zone.
    private func lookUpPlaces() async {
        var seen = Set(places.keys)
        for item in library.items {
            guard let k = FootageSections.placeKey(item), !seen.contains(k), let la = item.lat, let lo = item.lng else { continue }
            seen.insert(k)
            if let p = await TimeZoneBook.shared.place(lat: la, lng: lo) { places[k] = p }
        }
    }

    private var uploadingBar: some View {
        Button { showUploads = true } label: {
            HStack(spacing: 10) {
                ProgressView()
                Text(queue.pendingCount == 1 ? "1 clip is still uploading or being checked" : "\(queue.pendingCount) clips are still uploading or being checked")
                    .font(.footnote)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote)
            }
            .padding(12).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal)
        }
        .buttonStyle(.plain)
    }

    private var filmButton: some View {
        VStack(spacing: 6) {
            if let g = model.gatheringName {
                Text("Filming into \(g)").font(.caption.weight(.semibold)).lineLimit(1)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(.ultraThinMaterial, in: Capsule())
            }
            Button { showCamera = true } label: {
                Label("Film", systemImage: "video.fill").font(.headline).foregroundStyle(.white)
                    .padding(.horizontal, 34).padding(.vertical, 16).background(Color.red, in: Capsule())
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
            }
        }
        .padding(.bottom, 12)
        .accessibilityLabel("Film a video or take a photo")
    }

    private func tile(_ item: FootageItem) -> some View {
        Button { viewing = item } label: {
            Color.white.opacity(0.08).aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let image = library.previews[item.id] {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: item.isVideo ? "video" : "photo").font(.title2).foregroundStyle(.secondary)
                    }
                }
                .clipped()
                .overlay(alignment: .topLeading) {
                    Image(systemName: item.verified ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(item.verified ? .green : .orange)
                        .padding(4).background(.black.opacity(0.45), in: Circle()).padding(4)
                }
                .overlay(alignment: .bottomTrailing) {
                    if item.isVideo {
                        Text(item.lengthLabel).font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 2).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4)).padding(4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.isVideo ? "Video" : "Photo"), \(item.startedAt.formatted(date: .abbreviated, time: .shortened)), \(item.verified ? "verified" : "not verified")")
        .onAppear {
            library.wantPreview(item)
            if item.id == library.items.last?.id { Task { await library.loadMore() } }
        }
    }
}

/// Build 29: your clips in no crowd, in the same grid as before.
struct UntaggedClipsView: View {
    @ObservedObject var library: FootageLibrary
    @ObservedObject var queue: UploadQueue
    var body: some View { HomeView(library: library, queue: queue, untaggedOnly: true) }
}
