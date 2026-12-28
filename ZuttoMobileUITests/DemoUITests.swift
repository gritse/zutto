//
//  DemoUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The demo, from the welcome screen and back to it.
@MainActor
final class DemoUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTheDemoIsTriedAndLeft() {
        let app = XCUIApplication.launched(on: "firstLaunch")
        let notice = app.staticTexts["Demo: these machines are made up."]

        app.buttons["Try the Demo"].awaited().tap()
        notice.awaited()
        app.row("Studio Mac").awaited()
        app.row("Linux Server").awaited()

        // Its assistant takes a message, and works on it.
        app.row("Weather App").tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'assistant'")).firstMatch.awaited().tap()
        app.navigationBars["assistant"].awaited()
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()
        XCTAssertEqual(app.textViews["Message"].awaited().value as? String, "Message")
        app.textViews["Message"].typeText("Yes")
        app.enabledButton("Send").awaited().tap()

        // It is done while the person looks at the list.
        app.navigationBars.buttons.firstMatch.tap()
        app.row("Weather App").awaited()
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Needs you'")).firstMatch.awaitGone()

        notice.awaited()
        app.buttons["Leave"].tap()
        app.buttons["Try the Demo"].awaited()
        XCTAssertFalse(app.row("Studio Mac").exists)

        // It is not remembered.
        app.buttons["Try the Demo"].tap()
        notice.awaited()
        app.terminate()
        app.launch()
        app.buttons["Try the Demo"].awaited()
        XCTAssertFalse(notice.exists)
    }

    /// The notice stays over each of the lists, and without a machine too.
    func testTheWayOutIsAlwaysThere() {
        let app = XCUIApplication.launched(on: "firstLaunch")
        let leave = app.buttons["Leave"]

        app.buttons["Try the Demo"].awaited().tap()
        leave.awaited()

        app.buttons["Filter"].tap()
        app.staticTexts["Needs You"].awaited()
        XCTAssertTrue(leave.exists)
        app.buttons["Filter"].tap()

        app.chooseFromMenu("Edit")
        app.buttons["New Folder"].awaited()

        for machine in ["Studio Mac", "Linux Server"] {
            XCTAssertTrue(leave.exists)
            app.buttons["Remove \(machine)"].awaited().tap()
            app.staticTexts["Remove “\(machine)”?"].awaited()
            app.buttons["Remove"].firstMatch.tap()
            app.buttons["Remove \(machine)"].awaitGone()
        }

        // There is no machine for a folder.
        app.staticTexts["No Machines"].awaited()
        app.buttons["New Folder"].awaitGone()

        app.buttons["Done"].tap()
        app.staticTexts["No Machines"].awaited()

        // And no word that nothing needs anybody.
        app.buttons["Filter"].tap()
        app.buttons["Filtered by"].awaited()
        app.staticTexts["No Machines"].awaited()
        XCTAssertFalse(app.staticTexts["Nothing Needs You"].exists)
        app.buttons["Filter"].tap()
        app.staticTexts["No Machines"].awaited()

        // Below the list, and in its middle.
        for add in [app.toolbars.buttons["Add Machine"], app.collectionViews.buttons["Add Machine"]] {
            add.awaited().tap()
            app.navigationBars["New Machine"].awaited().buttons["Cancel"].tap()
            app.navigationBars["New Machine"].awaitGone()
        }

        leave.awaited().tap()
        app.buttons["Try the Demo"].awaited()
    }

    /// No machine is contacted, so nobody is asked whether it is theirs.
    func testAMachineIsAddedWithoutAQuestion() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.buttons["Try the Demo"].awaited().tap()
        app.chooseFromMenu("Add Machine")
        app.textFields["Host"].awaited().tap()
        app.textFields["Host"].typeText("attic.local")
        app.textFields["User"].tap()
        app.textFields["User"].typeText("robin")
        app.navigationBars["New Machine"].buttons["Add"].tap()

        app.navigationBars["New Machine"].awaitGone()
        XCTAssertFalse(app.staticTexts["Is This Your Machine?"].exists)
        app.row("attic.local").awaited()
    }

    /// Its key would let in nobody, so nobody can put it on a machine of theirs.
    func testTheDemosKeyIsNotHandedOut() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.buttons["Add a Machine"].awaited().tap()
        app.buttons["Copy Key"].awaited()
        app.buttons["Cancel"].tap()

        app.buttons["Try the Demo"].awaited().tap()
        app.chooseFromMenu("Add Machine")
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This is the demo'")).firstMatch.awaited()
        XCTAssertFalse(app.buttons["Copy Key"].exists)
        XCTAssertFalse(app.buttons["Share Key"].exists)
    }

    func testAboutIsReachedWithoutAMachine() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.buttons["About Zutto"].awaited().tap()
        app.navigationBars["About Zutto"].awaited().buttons["Close"].tap()
        app.buttons["Try the Demo"].awaited()
    }
}
