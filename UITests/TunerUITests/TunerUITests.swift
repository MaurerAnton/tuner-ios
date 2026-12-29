// SPDX-License-Identifier: GPL-3.0-only
// End-to-end XCUITest flows exercising Tuner displays, toolbar actions, Settings, Help, and About

import XCTest

final class TunerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestMode"]
        app.launch()
        return app
    }

    func testLaunchDisplaysMainPanelsAndLiveSyntheticReading() {
        let app = launchApp()
        XCTAssertTrue(app.otherElements["scopePanel"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.otherElements["spectrumPanel"].exists)
        XCTAssertTrue(app.otherElements["displayPanel"].exists)
        XCTAssertTrue(app.otherElements["meterPanel"].exists)
        XCTAssertTrue(app.staticTexts["displayMainNote"].exists)
        XCTAssertTrue(app.staticTexts["statusBarText"].exists)

        // Wait briefly for synthetic 440 Hz provider to produce A4
        let predicate = NSPredicate(format: "label == 'A'")
        expectation(for: predicate, evaluatedWith: app.staticTexts["displayMainNote"])
        waitForExpectations(timeout: 8)
    }

    func testToolbarTogglesFilterZoomLockAndStrobeStaff() {
        let app = launchApp()
        XCTAssertTrue(app.buttons["toolbarFilterButton"].waitForExistence(timeout: 8))

        app.buttons["toolbarFilterButton"].tap()
        XCTAssertTrue(app.staticTexts["scopeFilterBadge"].waitForExistence(timeout: 3))

        app.buttons["toolbarZoomButton"].tap()
        app.buttons["toolbarLockButton"].tap()
        XCTAssertTrue(app.images["displayLockIcon"].waitForExistence(timeout: 3))

        app.buttons["toolbarStrobeStaffButton"].tap()
        XCTAssertTrue(app.otherElements["strobePanel"].waitForExistence(timeout: 3))
    }

    func testSettingsTemperamentKeyThemeReferenceAndAbout() {
        let app = launchApp()
        XCTAssertTrue(app.buttons["navigationMenuButton"].waitForExistence(timeout: 8))
        app.buttons["navigationMenuButton"].tap()
        XCTAssertTrue(app.buttons["menuSettingsButton"].waitForExistence(timeout: 3))
        app.buttons["menuSettingsButton"].tap()

        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        // Open Reference picker and apply 432 Hz preset
        app.buttons["prefReferenceLink"].tap()
        XCTAssertTrue(app.buttons["referencePreset_432"].waitForExistence(timeout: 3))
        app.buttons["referencePreset_432"].tap()
        app.buttons["referenceApplyButton"].tap()

        XCTAssertTrue(app.staticTexts["prefReferenceSummary"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["prefReferenceSummary"].label, "432.00Hz")

        // Open Note Filter sub-screen
        app.buttons["prefNoteFilterLink"].tap()
        XCTAssertTrue(app.switches["prefFundamentalToggle"].waitForExistence(timeout: 3))
        app.switches["prefFundamentalToggle"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Open About sheet
        XCTAssertTrue(app.buttons["prefAboutButton"].waitForExistence(timeout: 3))
        app.buttons["prefAboutButton"].tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 3))
        app.buttons["aboutDoneButton"].tap()

        // Close Settings
        XCTAssertTrue(app.buttons["settingsDoneButton"].waitForExistence(timeout: 3))
        app.buttons["settingsDoneButton"].tap()
        XCTAssertTrue(app.otherElements["displayPanel"].waitForExistence(timeout: 3))
    }

    func testHelpScreenOpensAndDismisses() {
        let app = launchApp()
        XCTAssertTrue(app.buttons["navigationMenuButton"].waitForExistence(timeout: 8))
        app.buttons["navigationMenuButton"].tap()
        XCTAssertTrue(app.buttons["menuHelpButton"].waitForExistence(timeout: 3))
        app.buttons["menuHelpButton"].tap()

        XCTAssertTrue(app.navigationBars["Help"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["helpIntroductionTitle"].exists)
        app.buttons["helpDoneButton"].tap()
        XCTAssertTrue(app.otherElements["scopePanel"].waitForExistence(timeout: 3))
    }
}
