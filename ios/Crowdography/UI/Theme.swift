import ImageIO
import SwiftUI

/// Build 29 (Jeff 2026-12-01): the colors of Azel's design for the crowd screens: warm paper, Crowdography red, a tan outline.
enum Theme {
    static let paper = Color(red: 0.961, green: 0.945, blue: 0.922)
    static let card = Color.white.opacity(0.55)
    static let red = Color(red: 1.0, green: 0.098, blue: 0.2)
    static let tan = Color(red: 0.827, green: 0.659, blue: 0.4)
    static let ink = Color(red: 0.08, green: 0.08, blue: 0.08)
    static let soft = Color(red: 0.42, green: 0.42, blue: 0.42)
    static let night = Color(red: 0.11, green: 0.11, blue: 0.11)
}

/// A crowd's picture: the newest photo, or the first one-a-second frame of the newest video, or a plain panel.
struct CrowdCover: View {
    let photo: URL?
    let strip: URL?
    let key: String
    @State private var frame: CGImage?

    var body: some View {
        // Build 41 (Jeff 2026-12-01: "the upper right hand account button is not clickable"): a picture filling its box spills past
        // the box. The spill was hidden from view but still caught taps above the card, so the buttons above it did nothing.
        // Now the box is exactly its own size, and only the box takes taps.
        Color.clear.overlay {
            ZStack {
                LinearGradient(colors: [Theme.night, Color(red: 0.3, green: 0.08, blue: 0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let photo {
                    AsyncImage(url: photo) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
                } else if let frame {
                    Image(decorative: frame, scale: 1).resizable().scaledToFill()
                } else {
                    Image(systemName: "video").font(.title).foregroundStyle(.white.opacity(0.35))
                }
            }
            .allowsHitTesting(false)
        }
        .clipped()
        .contentShape(Rectangle())
        .task(id: key) {
            guard photo == nil, let strip else { return }
            let k = "cover-" + key
            var sheet = StripStore.shared.cached(k)
            if sheet == nil { sheet = await StripStore.shared.load(k, from: strip) }
            if let sheet { frame = sheet.cropping(to: StripLayout.cellRect(cell: 0, sheetSize: CGSize(width: sheet.width, height: sheet.height))) }
        }
    }
}

/// One frame from a clip's one-a-second strip at a given second, filling its box (for timeline thumbnails).
struct ClipThumb: View {
    let clip: GroupClip
    var second: Int = 0
    @State private var frame: CGImage?

    var body: some View {
        let at = StripLayout.locate(startMs: clip.startMs, endMs: clip.endMs, at: clip.startMs + second * 1000)
        let key = clip.id + "-" + String(at.strip)
        return Color.clear.overlay {   // build 41: the picture's spill takes no taps (see CrowdCover)
            ZStack {
                Theme.night
                if !clip.isVideo, let u = clip.viewURL {
                    AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { ProgressView().tint(.white) }
                } else if let frame {
                    Image(decorative: frame, scale: 1).resizable().scaledToFill()
                } else {
                    Image(systemName: clip.isVideo ? "video" : "photo").foregroundStyle(.white.opacity(0.4))
                }
            }
            .allowsHitTesting(false)
        }
        .clipped()
        .contentShape(Rectangle())
        .task(id: key) {
            guard clip.isVideo, clip.stripURLs.indices.contains(at.strip) else { return }
            var sheet = StripStore.shared.cached(key)
            if sheet == nil { sheet = await StripStore.shared.load(key, from: clip.stripURLs[at.strip]) }
            if let sheet { frame = sheet.cropping(to: StripLayout.cellRect(cell: at.cell, sheetSize: CGSize(width: sheet.width, height: sheet.height))) }
        }
    }
}
// Build 29 logo build: re-run after GitHub had no Mac free (2026-12-01).

/// Build 30 (Jeff 2026-12-01: the timeline "looks like it only works in horizontal"): a clip shown in its own shape, tall for
/// a clip filmed upright and wide for one filmed sideways, at a fixed height. Who filmed it and the verified mark sit on it.
struct ShapedClipThumb: View {
    let clip: GroupClip
    var height: CGFloat = 170
    @State private var image: CGImage?

    private var aspect: CGFloat {
        guard let image, image.height > 0 else { return 9.0 / 16.0 }
        return min(max(CGFloat(image.width) / CGFloat(image.height), 0.45), 1.9)
    }

    var body: some View {
        ZStack {
            Theme.night
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFill() }
            else { Image(systemName: clip.isVideo ? "video" : "photo").foregroundStyle(.white.opacity(0.4)) }
        }
        .allowsHitTesting(false)   // build 41: the picture's spill takes no taps (see CrowdCover)
        .frame(width: height * aspect, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .bottomLeading) {
            if clip.isVideo {
                Text(clip.lengthLabel).font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.6), in: Capsule()).padding(6)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(Initials.of(clip.filmedBy)).font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 22, height: 22).background(Theme.red, in: Circle()).overlay(Circle().stroke(.white, lineWidth: 2)).padding(6)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 15)).foregroundStyle(.white, Color(red: 0.12, green: 0.66, blue: 0.36))
                .padding(6).accessibilityLabel("Verified")
        }
        .animation(.easeOut(duration: 0.2), value: image != nil)
        .task(id: clip.id) { image = await load() }
    }

    /// A video's frame two seconds in, from its one-a-second strip; a photo itself, made small.
    private func load() async -> CGImage? {
        if clip.isVideo {
            let at = StripLayout.locate(startMs: clip.startMs, endMs: clip.endMs, at: clip.startMs + min(2, clip.seconds) * 1000)
            guard clip.stripURLs.indices.contains(at.strip) else { return nil }
            let key = clip.id + "-" + String(at.strip)
            var sheet = StripStore.shared.cached(key)
            if sheet == nil { sheet = await StripStore.shared.load(key, from: clip.stripURLs[at.strip]) }
            guard let sheet else { return nil }
            return sheet.cropping(to: StripLayout.cellRect(cell: at.cell, sheetSize: CGSize(width: sheet.width, height: sheet.height)))
        }
        guard let u = clip.viewURL, let (data, _) = try? await URLSession.shared.data(from: u),
              let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 600, kCGImageSourceCreateThumbnailWithTransform: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }
}
// Build 30: re-run after GitHub had no Mac free (2026-12-01 3:30 PM EST).
