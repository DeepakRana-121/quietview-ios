import XCTest

/// Taps through the app like a person and takes a picture of every screen.
final class ScreenTests: XCTestCase {
    @MainActor
    func testEveryScreen() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssert(app.buttons["Allow"].waitForExistence(timeout: 300))
        photo("1 permissions")
        app.buttons["Allow"].tap()
        ready(app)
        sleep(20)
        photo("2 home")

        app.buttons["Search videos"].tap()
        app.textFields.firstMatch.typeText("cat music")
        photo("3 search box")
        app.buttons["Search"].tap()
        sleep(15)
        photo("4 results")

        app.webViews.firstMatch.swipeDown()
        photo("5 pull to refresh")
        sleep(10)

        app.buttons["Ad blocker is on"].tap()
        XCTAssert(app.buttons["Ad blocker is off"].waitForExistence(timeout: 10))
        ready(app)
        sleep(5)
        photo("6 blocker off")
        app.buttons["Ad blocker is off"].tap()
        XCTAssert(app.buttons["Ad blocker is on"].waitForExistence(timeout: 10))
        ready(app)

        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["Done"].waitForExistence(timeout: 10))
        photo("7 settings")
        app.switches["Use light theme"].switches.firstMatch.tap()
        sleep(1)
        photo("8 settings light")
        app.buttons["Open-source licences"].tap()
        sleep(2)
        photo("9 licences")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Clear cookies and cache"].tap()
        sleep(1)
        photo("10 clear")
        app.buttons["Clear"].tap()
        XCTAssert(app.alerts.buttons.firstMatch.waitForExistence(timeout: 30))
        app.alerts.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        sleep(15)
        photo("11 home light")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        photo("12 landscape")
        XCUIDevice.shared.orientation = .portrait

        app.terminate()
        app.launch()
        ready(app)
        XCTAssertFalse(app.buttons["Allow"].exists, "The second start needs no permission")
        sleep(15)
        photo("13 second start")
    }

    /// The buttons exist under the setup screen too, so this waits until its text is gone.
    @MainActor
    private func ready(_ app: XCUIApplication) {
        let setup = app.staticTexts["Setting up ad blocker…"]
        _ = setup.waitForExistence(timeout: 3)
        XCTAssert(setup.waitForNonExistence(timeout: 300))
    }

    @MainActor
    private func photo(_ name: String) {
        // The build script takes the picture: on a busy computer the test's own pictures time out
        let wish = URL(filePath: "/tmp/\(name).want")
        XCTAssertNoThrow(try Data().write(to: wish))
        for _ in 0..<60 where FileManager.default.fileExists(atPath: wish.path(percentEncoded: false)) { sleep(1) }
    }
}
