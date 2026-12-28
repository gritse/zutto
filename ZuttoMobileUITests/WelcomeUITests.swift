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

    func testThePortIsTypedOver() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.buttons["Add a Machine"].awaited().tap()

        let port = app.textFields["Port"].awaited()

        XCTAssertEqual(port.value as? String, "22")
        port.tap()
        sleep(1)
        port.typeText("2222")
        XCTAssertEqual(port.value as? String, "2222")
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

        let notice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Your machines could not be saved'")).firstMatch

        app.row("Storefront").awaited()
        XCTAssertTrue(notice.exists)

        app.buttons["Filter"].tap()
        app.staticTexts["Needs You"].awaited()
        XCTAssertTrue(notice.exists)
        app.buttons["Filter"].tap()

        app.row("Storefront").awaited()
        app.chooseFromMenu("Edit")
        app.buttons["Edit Storefront"].awaited()
        XCTAssertTrue(notice.exists)

        // It is in the list with the rows, and a row still lands where it is dropped.
        let row = app.row("Storefront").coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
        let place = app.row("Infra").coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.9))

        row.press(forDuration: 1.2, thenDragTo: place, withVelocity: .slow, thenHoldForDuration: 1)

        let isBelow = expectation(for: NSPredicate { _, _ in
            MainActor.assumeIsolated { app.row("Storefront").frame.minY > app.row("Infra").frame.minY }
        }, evaluatedWith: nil)

        wait(for: [isBelow], timeout: 10)
        XCTAssertLessThan(app.row("Storefront").frame.minY, app.row("vim notes.md").frame.minY)
    }

    func testANewMachineIsKeptOnceItIsConnected() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.sendNewMachine()
        app.staticTexts["Is This Your Machine?"].awaited()
        app.buttons["Trust and Log In"].tap()
        app.staticTexts["Connected"].awaited()

        // For another one the form is empty again.
        app.buttons["Add Another"].tap()
        XCTAssertFalse(app.navigationBars["New Machine"].buttons["Add"].awaited().isEnabled)

        app.buttons["Cancel"].tap()
        app.row("studio.local").awaited()
    }

    func testAMachineThatWasOnlyTriedIsNotKept() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.sendNewMachine()
        app.staticTexts["Is This Your Machine?"].awaited()

        // Not trusted: back to the form, with what was typed, and out of it.
        app.buttons["Cancel"].tap()
        app.navigationBars["New Machine"].awaited()
        XCTAssertEqual(app.textFields["Host"].value as? String, "studio.local")

        app.buttons["Cancel"].tap()
        app.buttons["Add a Machine"].awaited()
        XCTAssertFalse(app.row("studio.local").exists)
    }
}
