import XCTest

final class MurmurSmokeTests: XCTestCase {
    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor private func tab(_ app: XCUIApplication, _ name: String) {
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing tab: " + name)
        button.tap()
    }

    @MainActor private func matchingText(_ app: XCUIApplication, _ phrase: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", phrase)).firstMatch
    }

    @MainActor private func setFillerSwitch(_ row: XCUIElement, value expected: String) {
        // On iOS 26 SwiftUI exposes the entire labeled row as a switch.
        // Its center (verified XCTest x=220,y=496) missed the actual control.
        let child = row.switches.firstMatch
        if child.exists && child.isHittable && child.frame.width < row.frame.width {
            child.tap()
        } else {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).tap()
        }
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected),
                                                object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed)
        XCTAssertEqual(row.value as? String, expected)
    }

    @MainActor func testPreviewJournalAndSettings() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Start dictating"].waitForExistence(timeout: 15))
        capture("01-dictate")

        tab(app, "History")
        let fixture = matchingText(app, "Prepare the release notes")
        XCTAssertTrue(fixture.waitForExistence(timeout: 10))
        XCTAssertTrue(matchingText(app, "Interrupted. Retry from the saved recording.").waitForExistence(timeout: 10))
        capture("02-history")

        fixture.tap()
        XCTAssertTrue(app.textViews["Transcript"].waitForExistence(timeout: 10))
        XCTAssertTrue((app.textViews["Transcript"].value as? String ?? "").contains("Prepare the release notes"))
        capture("03-transcript")
        app.navigationBars.buttons.firstMatch.tap()

        let search = app.searchFields.firstMatch
        if !search.isHittable { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("zz_no_matching_recording")
        XCTAssertTrue(matchingText(app, "Nothing here yet").waitForExistence(timeout: 10))
        let close = app.navigationBars["History"].buttons["Close"]
        let cancel = app.navigationBars["History"].buttons["Cancel"]
        if close.exists {
            close.tap()
        } else if cancel.exists {
            cancel.tap()
        } else {
            XCTFail("Cannot dismiss the search keyboard")
        }
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                  object: app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 10), .completed)
        XCTAssertTrue(fixture.waitForExistence(timeout: 10), "Dismissing search restores history")

        tab(app, "Dictionary")
        XCTAssertTrue(app.navigationBars["Dictionary"].waitForExistence(timeout: 10))
        XCTAssertTrue(matchingText(app, "Project notes").waitForExistence(timeout: 10))
        capture("04-dictionary")

        tab(app, "Settings")
        let filler = app.switches["Remove filler words"]
        XCTAssertTrue(filler.waitForExistence(timeout: 10))
        XCTAssertEqual(filler.value as? String, "1")
        capture("05-settings")
        setFillerSwitch(filler, value: "0")
        app.terminate()
        app.launch()
        tab(app, "Settings")
        XCTAssertTrue(filler.waitForExistence(timeout: 10))
        XCTAssertEqual(filler.value as? String, "0", "Local setting must survive restart")
        setFillerSwitch(filler, value: "1")
    }
}
