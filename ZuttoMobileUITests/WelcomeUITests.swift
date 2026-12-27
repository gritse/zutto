//
//  WelcomeUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// From the first launch to a form that can be sent.
@MainActor
final class WelcomeUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTheWelcomeLeadsToTheFormWhichWantsAHostAndAUser() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.buttons["Add a Machine"].awaited().tap()
        app.navigationBars["New Machine"].awaited()

        let add = app.buttons["Add"]

        XCTAssertFalse(add.isEnabled)

        app.textFields["Host"].tap()
        app.textFields["Host"].typeText("studio.local")
        app.textFields["User"].tap()
        app.textFields["User"].typeText("kim")

        XCTAssertTrue(add.isEnabled)

        app.buttons["Cancel"].tap()
        app.buttons["Add a Machine"].awaited()
    }
}
