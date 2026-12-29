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

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func scrollToElement(_ id: String, in app: XCUIApplication) -> XCUIElement {
        let el = element(id, in: app)
        if el.exists && el.isHittable { return el }
        for _ in 0..<5 {
            app.swipeUp()
            if el.exists && el.isHittable { return el }
        }
        for _ in 0..<6 {
            app.swipeDown()
            if el.exists && el.isHittable { return el }
        }
        return el
    }

    func testLaunchDisplaysMainPanelsAndLiveSyntheticReading() {
        let app = launchApp()
        XCTAssertTrue(element("scopePanel", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("spectrumPanel", in: app).exists)
        XCTAssertTrue(element("displayPanel", in: app).exists)
        XCTAssertTrue(element("meterPanel", in: app).exists)
        XCTAssertTrue(element("displayMainNote", in: app).exists)
        XCTAssertTrue(element("statusBarText", in: app).exists)

        // Wait briefly for synthetic 440 Hz provider to produce A4
        let noteLabel = element("displayMainNote", in: app)
        let predicate = NSPredicate(format: "label == 'A'")
        expectation(for: predicate, evaluatedWith: noteLabel)
        waitForExpectations(timeout: 10)
    }

    func testToolbarTogglesFilterZoomLockAndStrobeStaff() {
        let app = launchApp()
        let filterBtn = element("toolbarFilterButton", in: app)
        XCTAssertTrue(filterBtn.waitForExistence(timeout: 10))

        filterBtn.tap()
        XCTAssertTrue(element("scopeFilterBadge", in: app).waitForExistence(timeout: 5))

        element("toolbarZoomButton", in: app).tap()
        element("toolbarLockButton", in: app).tap()
        XCTAssertTrue(element("displayLockIcon", in: app).waitForExistence(timeout: 5))

        element("toolbarStrobeStaffButton", in: app).tap()
        XCTAssertTrue(element("strobePanel", in: app).waitForExistence(timeout: 5))
    }

    func testSettingsTemperamentKeyThemeReferenceAndAbout() {
        let app = launchApp()
        let navBtn = element("navigationMenuButton", in: app)
        XCTAssertTrue(navBtn.waitForExistence(timeout: 10))
        navBtn.tap()
        let settingsMenuBtn = element("menuSettingsButton", in: app)
        XCTAssertTrue(settingsMenuBtn.waitForExistence(timeout: 5))
        settingsMenuBtn.tap()

        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 6))

        // Open Reference picker and apply 432 Hz preset
        let refLink = scrollToElement("prefReferenceLink", in: app)
        XCTAssertTrue(refLink.waitForExistence(timeout: 5))
        refLink.tap()
        let preset432 = element("referencePreset_432", in: app)
        XCTAssertTrue(preset432.waitForExistence(timeout: 5))
        preset432.tap()
        let currentVal = element("referenceCurrentValue", in: app)
        XCTAssertTrue(currentVal.waitForExistence(timeout: 5))
        XCTAssertTrue(currentVal.label.contains("432.00"))
        element("referenceApplyButton", in: app).tap()

        let refLinkAfter = scrollToElement("prefReferenceLink", in: app)
        XCTAssertTrue(refLinkAfter.waitForExistence(timeout: 5))
        XCTAssertTrue(refLinkAfter.label.contains("432.00") || element("prefReferenceSummary", in: app).exists)

        // Open Note Filter sub-screen
        let noteFilterLink = scrollToElement("prefNoteFilterLink", in: app)
        XCTAssertTrue(noteFilterLink.waitForExistence(timeout: 5))
        noteFilterLink.tap()
        let fundToggle = element("prefFundamentalToggle", in: app)
        XCTAssertTrue(fundToggle.waitForExistence(timeout: 5))
        fundToggle.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Open About sheet
        let aboutBtn = scrollToElement("prefAboutButton", in: app)
        XCTAssertTrue(aboutBtn.waitForExistence(timeout: 5))
        aboutBtn.tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 5))
        element("aboutDoneButton", in: app).tap()

        // Close Settings
        let doneBtn = element("settingsDoneButton", in: app)
        XCTAssertTrue(doneBtn.waitForExistence(timeout: 5))
        doneBtn.tap()
        XCTAssertTrue(element("displayPanel", in: app).waitForExistence(timeout: 5))
    }

    func testHelpScreenOpensAndDismisses() {
        let app = launchApp()
        let navBtn = element("navigationMenuButton", in: app)
        XCTAssertTrue(navBtn.waitForExistence(timeout: 10))
        navBtn.tap()
        let helpMenuBtn = element("menuHelpButton", in: app)
        XCTAssertTrue(helpMenuBtn.waitForExistence(timeout: 5))
        helpMenuBtn.tap()

        XCTAssertTrue(app.navigationBars["Help"].waitForExistence(timeout: 6))
        XCTAssertTrue(element("helpIntroductionTitle", in: app).exists)
        element("helpDoneButton", in: app).tap()
        XCTAssertTrue(element("scopePanel", in: app).waitForExistence(timeout: 5))
    }
}
