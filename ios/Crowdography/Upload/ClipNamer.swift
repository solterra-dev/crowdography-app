import CoreGraphics
import Foundation
import ImageIO
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Build 29 (Jeff 2026-12-01: name clips with AI from the one-frame-a-second pictures, using a free model so naming costs
/// nothing): the phone that filmed a clip names it with Apple's own on-phone AI. Nothing leaves the phone except the name.
///   1. Apple's picture recognition lists what is in a few of the frames (on every iPhone).
///   2. On iPhones with Apple Intelligence, Apple's on-phone writing model turns that list into a 2 to 4 word name.
///      Other iPhones use the two things seen most, like "Flowers · Garden".
/// The name is sent marked "ai"; a name the person types always wins.
enum ClipNamer {
    /// Things Apple's recognition reports that say nothing about the scene.
    private static let skip: Set<String> = ["structure", "material", "textile", "liquid", "water_body", "people", "adult", "art", "conveyance", "consumer_electronics", "machine"]

    /// A name for a clip from frames of it, or nil when nothing was recognized well enough.
    static func name(frames: [CGImage]) async -> String? {
        let things = labels(frames)
        guard !things.isEmpty else { return nil }
        if let written = await writtenName(things) { return written }
        return things.prefix(2).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " · ")
    }

    /// What is in the frames, most certain first, as plain words ("wedding dress", "garden").
    static func labels(_ frames: [CGImage]) -> [String] {
        var score: [String: Float] = [:]
        for f in frames {
            let req = VNClassifyImageRequest()
            try? VNImageRequestHandler(cgImage: f, options: [:]).perform([req])
            for o in (req.results ?? []) where o.confidence > 0.3 && !skip.contains(o.identifier) {
                score[o.identifier, default: 0] += o.confidence
            }
        }
        return score.sorted { $0.value > $1.value }.prefix(6).map { $0.key.replacingOccurrences(of: "_", with: " ") }
    }

    /// Apple's on-phone writing model, where the phone has it. Nil otherwise or if it gives nothing usable.
    private static func writtenName(_ things: [String]) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard SystemLanguageModel.default.isAvailable else { return nil }
            let session = LanguageModelSession(instructions: "You name short video clips for a timeline. Reply with only the name: 2 to 4 plain words, no quotes, no punctuation at the end.")
            guard let r = try? await session.respond(to: "Things seen in the clip, most certain first: \(things.joined(separator: ", ")). Name the clip.") else { return nil }
            return clean(r.content)
        }
        #endif
        return nil
    }

    /// Tidies a written name: one line, no quotes, at most 4 words and 40 characters.
    static func clean(_ s: String) -> String? {
        let line = s.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let bare = line.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’.:!* ").union(.whitespaces))
        let words = bare.split(separator: " ").prefix(4).joined(separator: " ")
        guard !words.isEmpty else { return nil }
        return String(words.prefix(40))
    }

    /// Up to `count` frames spread through a strip sheet saved on the phone.
    static func frames(stripFile: URL, frameCount: Int, count: Int = 4) -> [CGImage] {
        guard let src = CGImageSourceCreateWithURL(stripFile as CFURL, nil), let sheet = CGImageSourceCreateImageAtIndex(src, 0, nil), frameCount > 0 else { return [] }
        let size = CGSize(width: sheet.width, height: sheet.height)
        let picks = Set((0..<count).map { min(frameCount - 1, ($0 * frameCount) / max(count, 1) + frameCount / (count * 2)) })
        return picks.sorted().compactMap { sheet.cropping(to: StripLayout.cellRect(cell: $0, sheetSize: size)) }
    }

    /// The picture itself, made small, for a photo.
    static func frames(photoFile: URL) -> [CGImage] {
        guard let src = CGImageSourceCreateWithURL(photoFile as CFURL, nil) else { return [] }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 640, kCGImageSourceCreateThumbnailWithTransform: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary).map { [$0] } ?? []
    }
}
