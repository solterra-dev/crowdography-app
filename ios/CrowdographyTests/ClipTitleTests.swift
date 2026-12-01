import XCTest
@testable import Crowdography

/// Build 26 (Jeff 2026-11-29): clips are named by place and local time where they were filmed.
final class ClipTitleTests: XCTestCase {
    let chicago = TimeZone(identifier: "America/Chicago")!
    // 2026-11-29 21:47:57 UTC = 3:47 PM in Minneapolis
    let at = Date(timeIntervalSince1970: 1_795_988_877)

    func testTitleUsesLandmarkAndLocalTime() {
        let p = TimeZoneBook.Place(zone: chicago, name: "Bloomington, MN", landmark: "Minneapolis-Saint Paul International Airport")
        XCTAssertEqual(ClipTitle.title(place: p, at: at, isPhoto: false), "Minneapolis-Saint Paul International Airport · 3:47 PM CST")
    }
    func testTitleFallsBackToTown() {
        let p = TimeZoneBook.Place(zone: chicago, name: "Bloomington, MN")
        XCTAssertEqual(ClipTitle.title(place: p, at: at, isPhoto: false), "Bloomington, MN · 3:47 PM CST")
    }
    func testDetailShowsDateLengthAndGroupButNoPartOne() {
        let d = ClipTitle.detail(startedAt: at, endedAt: at.addingTimeInterval(184), zone: chicago, isPhoto: false, segmentNo: 1, groupName: "Trip home")
        XCTAssertEqual(d, "Nov 29 · 3 min 4 s · Group: Trip home")
    }
    func testDetailShowsPartTwoForALongRecording() {
        let d = ClipTitle.detail(startedAt: at, endedAt: at.addingTimeInterval(42), zone: chicago, isPhoto: false, segmentNo: 2, groupName: nil)
        XCTAssertEqual(d, "Nov 29 · 42 s · Part 2")
    }
    func testLengths() {
        XCTAssertEqual(ClipTitle.length(42), "42 s")
        XCTAssertEqual(ClipTitle.length(180), "3 min")
        XCTAssertEqual(ClipTitle.length(3720), "1 h 2 min")
    }
    func testProblemInPlainWords() {
        XCTAssertEqual(ClipTitle.problem(["inside_area"]), "Not verified: it was filmed outside the group's area.")
    }
}
