import Foundation

/// Build 29 (Jeff 2026-12-01): the crowd's timeline. Clips filmed at overlapping times (or within a minute of each other)
/// form one moment; each moment is named from its clips' names, a name the person gave first, then the phone AI's.
struct CrowdMoment: Identifiable, Equatable {
    let clips: [GroupClip]
    var id: String { clips.first?.id ?? "" }
    var startMs: Int { clips.map(\.startMs).min() ?? 0 }
    var endMs: Int { clips.map(\.endMs).max() ?? 0 }
    /// Different people or phones filming it.
    var angles: Int { Set(clips.map(\.phoneKey)).count }

    /// The moment's name: the most used name a person gave, else the most used name the phones' AI gave, else nil.
    var name: String? {
        for source in ["person", "ai"] {
            let names = clips.filter { $0.titleSource == source }.compactMap(\.title)
            if let best = Dictionary(grouping: names, by: { $0 }).max(by: { a, b in a.value.count != b.value.count ? a.value.count < b.value.count : a.key > b.key })?.key { return best }
        }
        return nil
    }
    var nameIsAI: Bool { name != nil && !clips.contains { $0.titleSource == "person" && $0.title == name } }

    /// "Garden shoot · 3 angles", "3 angles", "Photo".
    var subtitle: String {
        let count = angles > 1 ? "\(angles) angles" : (clips.count > 1 ? "\(clips.count) clips" : (clips.first?.isVideo == false ? "Photo" : "1 angle"))
        return [name, count].compactMap { $0 }.joined(separator: " · ")
    }
}

enum CrowdMoments {
    /// Clips starting within this long after the moment so far ends still join it.
    static let gapMs = 60_000

    /// Newest moment first, as in Azel's design.
    static func build(_ clips: [GroupClip]) -> [CrowdMoment] {
        var out: [[GroupClip]] = []
        var end = Int.min
        for c in clips.sorted(by: { $0.startMs < $1.startMs }) {
            if var last = out.last, c.startMs <= end + gapMs {
                last.append(c); out[out.count - 1] = last; end = max(end, c.endMs)
            } else {
                out.append([c]); end = c.endMs
            }
        }
        return out.reversed().map { CrowdMoment(clips: $0) }
    }
}
