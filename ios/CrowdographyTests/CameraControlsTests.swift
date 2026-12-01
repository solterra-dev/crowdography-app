import XCTest
@testable import Crowdography

/// Build 27 (Jeff 2026-11-30): camera controls, the selfie camera's direction, and interrupted refreshes.
final class CameraControlsTests: XCTestCase {
    func testZoomAndShutterLabels() {
        XCTAssertEqual(CameraControls.label(0.5), "0.5")
        XCTAssertEqual(CameraControls.label(1), "1")
        XCTAssertEqual(CameraControls.label(2.449), "2.4")
        XCTAssertEqual(CameraControls.label(5), "5")
        XCTAssertEqual(CameraControls.shutterLabel(1.0 / 60), "1/60")
        XCTAssertEqual(CameraControls.shutterLabel(1.0 / 8000), "1/8000")
    }

    func testSelfiePathLooksTheOtherWay() throws {
        let loc: [[Double]] = [[0, 40, -83, 5, 0, -1, 200]]
        let aim: [[Double]] = [[0, 30, 0, 0, 0, 0, 1, -1, -1]]
        let back = try XCTUnwrap(CameraPath(data: try XCTUnwrap(CameraPath.encode(startedAt: Date(), frame: "true_north", loc: loc, aim: aim))))
        XCTAssertEqual(back.camera, "back")
        XCTAssertEqual(try XCTUnwrap(back.pose(at: 0)?.azimuth), 30, accuracy: 0.01)
        let frontData = try XCTUnwrap(CameraPath.encode(startedAt: Date(), frame: "true_north", loc: loc, aim: aim, camera: "front"))
        XCTAssertTrue(String(decoding: frontData, as: UTF8.self).contains("\"camera\":\"front\""))
        let front = try XCTUnwrap(CameraPath(data: frontData))
        XCTAssertEqual(try XCTUnwrap(front.pose(at: 0)?.azimuth), 210, accuracy: 0.01)
    }

    func testInterruptedRefreshIsNotAProblem() {
        XCTAssertTrue(FootageLibrary.wasCancelled(URLError(.cancelled)))
        XCTAssertTrue(FootageLibrary.wasCancelled(CancellationError()))
        XCTAssertFalse(FootageLibrary.wasCancelled(URLError(.notConnectedToInternet)))
    }
}

final class CameraQualityTests: XCTestCase {
    func testPhotoSizeLabels() {
        XCTAssertEqual(CameraControls.PhotoSize(width: 4032, height: 3024).label, "12 MP")
        XCTAssertEqual(CameraControls.PhotoSize(width: 8064, height: 6048).label, "48 MP")
        XCTAssertEqual(CameraControls.VideoQuality.uhd4K.label, "4K")
        XCTAssertEqual(CameraControls.VideoQuality.hd1080.label, "1080p")
    }
}

final class MotionLevelTests: XCTestCase {
    func testHowThePhoneIsHeld() {
        XCTAssertEqual(MotionLevel.roll(gx: 0, gy: -1), 0, accuracy: 0.01, "upright")
        XCTAssertEqual(MotionLevel.roll(gx: -1, gy: 0), -90, accuracy: 0.01, "turned left onto its side")
        XCTAssertEqual(MotionLevel.roll(gx: 1, gy: 0), 90, accuracy: 0.01, "turned right onto its side")
        XCTAssertEqual(MotionLevel.nearestQuadrant(-84), -90)
        XCTAssertEqual(MotionLevel.nearestQuadrant(179), 180)
        XCTAssertEqual(MotionLevel.nearestQuadrant(-179), 180)
        XCTAssertEqual(MotionLevel.difference(-179, 180), 1, accuracy: 0.01)
        XCTAssertEqual(MotionLevel.difference(3, 0), 3, accuracy: 0.01)
    }
}
