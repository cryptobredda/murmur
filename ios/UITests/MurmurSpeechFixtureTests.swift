import XCTest

final class MurmurSpeechFixtureTests: XCTestCase {
    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testSyntheticSavedAudioRecognition() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["MURMUR_SYNTHETIC_QA"] = "1"
        app.launch()
        XCTAssertTrue(app.buttons["Start dictating"].waitForExistence(timeout: 15))
        app.tabBars.buttons["History"].tap()
        let row = app.staticTexts["Saved recording"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The actual seeded audio record is not visible")
        row.tap()
        let retry = app.buttons["Reprocess saved audio"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10), "No saved-audio action")
        if !retry.isHittable { app.swipeUp() }
        capture("01-before-real-speech")
        retry.tap()

        // In the disposable synthetic simulator only, allow the ordinary OS speech
        // permission dialog if simctl did not support pre-granting that permission.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let transcript = app.textViews["Transcript"]
        let deadline = Date().addingTimeInterval(220)
        while Date() < deadline {
            let permission = springboard.alerts.firstMatch
            if permission.exists {
                let allow = permission.buttons["Allow"]
                let ok = permission.buttons["OK"]
                if allow.exists { allow.tap() }
                else if ok.exists { ok.tap() }
            }
            if app.alerts["Murmur"].exists {
                capture("02-product-reported-error")
                let actual = app.alerts["Murmur"].staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
                XCTFail("Actual native app reported: " + actual)
                return
            }
            if transcript.exists, let value = transcript.value as? String, !value.isEmpty {
                capture("02-real-transcript")
                let normalized = value.lowercased().replacingOccurrences(of: "[^a-z0-9 ]", with: "", options: .regularExpression)
                XCTAssertTrue(normalized.contains("blue notebook") && normalized.contains("calendar entry"), "Actual transcription did not contain both target phrases: " + value)
                app.terminate()
                app.launch()
                app.tabBars.buttons["History"].tap()
                let completedRow = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "blue notebook")).firstMatch
                XCTAssertTrue(completedRow.waitForExistence(timeout: 10), "Actual transcript was not persisted")
                completedRow.tap()
                XCTAssertTrue(transcript.waitForExistence(timeout: 10))
                XCTAssertEqual(transcript.value as? String, value)
                capture("03-persisted-real-transcript")
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
        capture("02-timeout")
        XCTFail("No actual native text obtained within 220 seconds")
    }
}
