import XCTest

final class MurmurTabletSmokeTests: XCTestCase {
    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor private func tab(_ app: XCUIApplication, _ name: String) {
        let tabBarButton = app.tabBars.buttons[name]
        if tabBarButton.exists && tabBarButton.isHittable {
            tabBarButton.tap()
            return
        }
        // iPadOS may expose the native top tab control outside the tab-bar AX element.
        let button = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing iPad tab: " + name)
        XCTAssertTrue(button.isHittable, "Unhittable iPad tab: " + name)
        button.tap()
    }

    @MainActor private func matchingText(_ app: XCUIApplication, _ phrase: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", phrase)).firstMatch
    }

    @MainActor func testTabletStoreViews() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Start dictating"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Start dictating"].isHittable)
        capture("01-ipad-dictate")

        tab(app, "History")
        let fixture = matchingText(app, "Prepare the release notes")
        XCTAssertTrue(fixture.waitForExistence(timeout: 10))
        XCTAssertTrue(matchingText(app, "Interrupted. Retry from the saved recording.").waitForExistence(timeout: 10))
        XCTAssertTrue(fixture.isHittable)
        capture("02-ipad-history")

        fixture.tap()
        let transcript = app.textViews["Transcript"]
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))
        XCTAssertTrue((transcript.value as? String ?? "").contains("Prepare the release notes"))
        capture("03-ipad-transcript")

        tab(app, "Dictionary")
        XCTAssertTrue(matchingText(app, "Project notes").waitForExistence(timeout: 10))
        capture("04-ipad-dictionary")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 10))

        tab(app, "Settings")
        let filler = app.switches["Remove filler words"]
        XCTAssertTrue(filler.waitForExistence(timeout: 10))
        XCTAssertEqual(filler.value as? String, "1")
        capture("05-ipad-settings")
        // This is tablet-layout/store screenshot QA. iPhone CI already tests
        // settings persistence; neither path exercises a real microphone or ASR.
    }
}
