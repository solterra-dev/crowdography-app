import Foundation

/// How a clip is named in the uploads list (Jeff 2026-11-29: "terrible video naming convention!", then approved this).
/// Title: the place and the local time where it was filmed, "Minneapolis-Saint Paul International Airport · 3:47 PM CST".
/// Line two: the date there, the length, the group, and "Part 2" only when a long recording rolled into a new piece.
enum ClipTitle {
    static func title(place: TimeZoneBook.Place?, at: Date, isPhoto: Bool) -> String {
        let name = place?.landmark ?? place?.name ?? (isPhoto ? "Photo" : "Video")
        return name + " · " + time(at, zone: place?.zone)
    }
    static func detail(startedAt: Date, endedAt: Date, zone: TimeZone?, isPhoto: Bool, segmentNo: Int, groupName: String?) -> String {
        var parts = [date(startedAt, zone: zone), isPhoto ? "Photo" : length(endedAt.timeIntervalSince(startedAt))]
        if segmentNo > 1 { parts.append("Part \(segmentNo)") }
        if let g = groupName, !g.isEmpty { parts.append("Group: " + g) }
        return parts.joined(separator: " · ")
    }
    /// "3 min 4 s", "42 s", "1 h 2 min".
    static func length(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded()))
        if s < 60 { return "\(s) s" }
        if s < 3600 { return "\(s / 60) min" + (s % 60 > 0 ? " \(s % 60) s" : "") }
        return "\(s / 3600) h" + ((s % 3600) / 60 > 0 ? " \((s % 3600) / 60) min" : "")
    }
    static func time(_ d: Date, zone: TimeZone?) -> String { format(d, "h:mm a zzz", zone) }
    static func date(_ d: Date, zone: TimeZone?) -> String { format(d, "MMM d", zone) }
    private static func format(_ d: Date, _ pattern: String, _ zone: TimeZone?) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = pattern; f.timeZone = zone ?? .current
        return f.string(from: d)
    }
    /// The server's check names in plain words.
    static func problem(_ checks: [String]) -> String {
        let words: [String: String] = [
            "inside_area": "it was filmed outside the group's area",
            "inside_time_window": "it was filmed outside the group's time",
            "gathering_open": "the group is closed",
            "file_hash_matches": "the stored file is not the one this phone filmed",
            "file_size_matches": "the stored file is not the one this phone filmed",
            "signature_valid": "this phone's signature did not match",
            "device_genuine": "this phone did not pass the genuine-phone check",
            "ticket_matches": "its recording ticket did not match",
            "ticket_unused": "its recording ticket was already used",
            "ticket_not_expired": "recording started after its ticket ran out",
            "recorded_after_ticket": "recording started before its ticket",
            "times_sane": "its start and end times do not add up",
            "piece_length_ok": "the piece is longer than 15 minutes",
            "size_within_limits": "the file is bigger than 4K video allows",
            "format_allowed": "the file type is not accepted",
            "chain_ok": "it does not follow on from the previous piece",
        ]
        let reasons = checks.map { words[$0] ?? $0.replacingOccurrences(of: "_", with: " ") }
        return reasons.isEmpty ? "Not verified." : "Not verified: " + reasons.joined(separator: "; ") + "."
    }
}
