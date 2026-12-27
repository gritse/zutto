//
//  WelcomeUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// From the first launch to a form that can be sent, and the way on where the list of
/// machines cannot be read or saved.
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

    func testAListThatCannotBeReadSaysSoAndIsBegunAnewAfterAQuestion() {
        let app = XCUIApplication.launched(on: "unreadableList")

        app.staticTexts["Your Machines Are Not Shown"].awaited()

        app.buttons["Start Over…"].tap()
        app.staticTexts["Start with an empty list?"].awaited()
        app.buttons["Start Over"].firstMatch.tap()

        app.buttons["Add a Machine"].awaited()
    }

    func testAListThatWasNotSavedSaysSoOverTheMachines() {
        let app = XCUIApplication.launched(on: "notSaved")

        app.row("Storefront").awaited()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Your machines could not be saved'")).firstMatch.exists)
    }
}
