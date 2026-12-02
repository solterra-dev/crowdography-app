import XCTest

/// Taps the home screen's buttons on a simulated iPhone (Jeff 2026-12-01: "the upper right hand account button is not
/// clickable"). The app opens with sample crowds whose cover picture is very tall, like an upright photo.
final class HomeButtonsUITests: XCTestCase {
    private func openHome() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestHome"]
        app.launch()
        let profile = app.buttons["Your profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 15), "the home screen did not open")
        // Wait for the splash screen to fade (it stays at least 2.5 seconds) and the covers to load.
        let splash = app.staticTexts["Checking this phone is genuine…"]
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: splash)
        wait(for: [gone], timeout: 10)
        sleep(2)
        return app
    }

    private func describeWhereTheTapWent(_ app: XCUIApplication) -> String {
        if app.buttons["Invite"].exists { return "the tap opened a crowd's timeline instead" }
        if app.navigationBars["Start a crowd"].exists { return "the tap opened Start a crowd instead" }
        if app.navigationBars["Join with a code"].exists { return "the tap opened Join instead" }
        return "nothing happened. Screen now: " + String(app.debugDescription.prefix(2500))
    }

    func testProfileButtonOpensProfile() {
        let app = openHome()
        app.buttons["Your profile"].tap()
        let opened = app.navigationBars["Profile"].waitForExistence(timeout: 5)
        XCTAssertTrue(opened, "PROFILE BUTTON: " + describeWhereTheTapWent(app))
    }

    func testStartCrowdOpens() {
        let app = openHome()
        app.buttons["Start a crowd"].tap()
        XCTAssertTrue(app.navigationBars["Start a crowd"].waitForExistence(timeout: 5), "START A CROWD: " + describeWhereTheTapWent(app))
    }

    func testJoinOpens() {
        let app = openHome()
        app.buttons["Join with code"].tap()
        XCTAssertTrue(app.navigationBars["Join with a code"].waitForExistence(timeout: 5), "JOIN: " + describeWhereTheTapWent(app))
    }
}
