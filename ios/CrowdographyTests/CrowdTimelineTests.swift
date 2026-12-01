import XCTest
@testable import Crowdography

/// Build 29 (Jeff 2026-12-01): the crowd timeline's moments and the phone AI's clip names.
final class CrowdTimelineTests: XCTestCase {
    private func clip(_ id: String, _ start: Int, _ len: Int, phone: String, title: String? = nil, source: String? = nil, photo: Bool = false) -> GroupClip {
        var d: [String: Any] = ["capture_id": id, "start_ms": start, "end_ms": start + len, "phone_key": phone, "kind": photo ? "photo" : "video"]
        if let title { d["title"] = title; d["title_source"] = source ?? "ai" }
        return GroupClip(d)!
    }

    func testClipsFilmedTogetherFormOneMomentNewestFirst() {
        let a = clip("A", 0, 60_000, phone: "p1"), b = clip("B", 30_000, 60_000, phone: "p2"), c = clip("C", 100_000, 10_000, phone: "p3")
        let late = clip("D", 600_000, 5_000, phone: "p1")
        let m = CrowdMoments.build([late, c, a, b])
        XCTAssertEqual(m.count, 2, "within a minute of each other is one moment; ten minutes later is another")
        XCTAssertEqual(m.first?.clips.map(\.id), ["D"], "newest first")
        XCTAssertEqual(m.last?.clips.map(\.id), ["A", "B", "C"])
        XCTAssertEqual(m.last?.angles, 3)
        XCTAssertEqual(m.last?.subtitle, "3 angles")
    }

    func testAPersonsNameBeatsTheAIsName() {
        let m = CrowdMoment(clips: [clip("A", 0, 1000, phone: "p1", title: "Flowers · Garden", source: "ai"),
                                    clip("B", 0, 1000, phone: "p2", title: "Garden shoot", source: "person"),
                                    clip("C", 0, 1000, phone: "p3", title: "Flowers · Garden", source: "ai")])
        XCTAssertEqual(m.name, "Garden shoot")
        XCTAssertFalse(m.nameIsAI)
        XCTAssertEqual(m.subtitle, "Garden shoot · 3 angles")
        let ai = CrowdMoment(clips: [clip("A", 0, 1000, phone: "p1", title: "Garden pathway", source: "ai")])
        XCTAssertEqual(ai.name, "Garden pathway")
        XCTAssertTrue(ai.nameIsAI)
        XCTAssertEqual(CrowdMoment(clips: [clip("P", 0, 0, phone: "p1", photo: true)]).subtitle, "Photo")
    }

    func testWrittenNamesAreTidied() {
        XCTAssertEqual(ClipNamer.clean("\"Garden shoot.\"\nThis clip shows"), "Garden shoot")
        XCTAssertEqual(ClipNamer.clean("Bride and groom walking together outside"), "Bride and groom walking")
        XCTAssertNil(ClipNamer.clean("  \n"))
    }

    func testInviteSharesTheCodeUntilTheLinkPageIsLive() {
        let t = CrowdTimelineView.inviteText(name: "Wedding", code: "K7Q2M9XA")
        XCTAssertTrue(t.contains("K7Q2M9XA"))
        XCTAssertFalse(t.contains("http"), "no link that goes nowhere")
    }
}
