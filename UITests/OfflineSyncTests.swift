import Foundation
import XCTest

final class OfflineSyncTests: XCTestCase {
    @MainActor
    func testOfflineSubmissionSurvivesRelaunchAndSyncs() throws {
        let config = ProcessInfo.processInfo.environment
        let endpoint = config["FIELDCHECK_UI_ENDPOINT"] ?? "http://127.0.0.1:18447/submissions"
        let control = config["FIELDCHECK_UI_CONTROL"] ?? "http://127.0.0.1:18448/reconnect"
        let app = XCUIApplication()
        app.launchEnvironment = [
            "FIELDCHECK_TEST_RUN": UUID().uuidString,
            "FIELDCHECK_TEST_ENDPOINT": endpoint
        ]
        app.launch()

        XCTAssertTrue(app.navigationBars["FieldCheck"].waitForExistence(timeout: 10))
        let passes = app.buttons.matching(identifier: "Pass")
        let failures = app.buttons.matching(identifier: "Fail")
        XCTAssertEqual(passes.count, 3)
        passes.element(boundBy: 0).tap()
        passes.element(boundBy: 1).tap()
        failures.element(boundBy: 2).tap()

        let submit = app.buttons["Submit inspection"]
        XCTAssertFalse(submit.isEnabled)
        let note = app.descendants(matching: .any)
            .matching(identifier: "Issue for No visible leaks").firstMatch
        XCTAssertTrue(note.exists)
        note.tap()
        note.typeText("Oil under the pump")
        if !submit.isHittable { app.swipeUp() }
        submit.tap()
        XCTAssertTrue(app.staticTexts["Pending sync"].waitForExistence(timeout: 12))

        capture("demo-01-saved-offline", app.screenshot())
        app.terminate()
        capture("demo-02-app-closed", XCUIScreen.main.screenshot())
        app.launch()
        XCTAssertTrue(app.staticTexts["Pending sync"].waitForExistence(timeout: 12))
        XCTAssertEqual(note.value as? String, "Oil under the pump")
        capture("demo-03-reopened", app.screenshot())

        let reconnected = expectation(description: "Start the local FastAPI server")
        let url = try XCTUnwrap(URL(string: control))
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        URLSession.shared.dataTask(with: request) { _, response, error in
            XCTAssertNil(error)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 204)
            reconnected.fulfill()
        }.resume()
        wait(for: [reconnected], timeout: 16)
        XCTAssertTrue(app.staticTexts["Submitted"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Retry sync"].exists)
        capture("demo-04-submitted", app.screenshot())
    }

    private func capture(_ name: String, _ screenshot: XCUIScreenshot) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
