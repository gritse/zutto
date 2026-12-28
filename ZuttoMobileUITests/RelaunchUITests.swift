//
//  RelaunchUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// What the person left is there after iOS ended the app: the open tab, the message in it, and
/// the form of a new machine.
@MainActor
final class RelaunchUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTheOpenTabAndWhatIsWrittenInItAreThereAgain() {
        let app = XCUIApplication.launched(keeping: UUID().uuidString)

        app.openTab("npm run dev", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()
        app.textViews["Message"].awaited().typeText("run the tests")

        app.launchAgain()

        app.navigationBars["npm run dev"].awaited()
        XCTAssertTrue((app.textViews["Message"].awaited().value as? String)?.lowercased().contains("run the tests") == true)
        XCTAssertFalse(app.keyboards.firstMatch.exists)

        // Back in the list, that is what the next run begins with, and the text stays.
        app.navigationBars["npm run dev"].buttons.firstMatch.tap()
        app.row("Storefront").awaited()

        app.launchAgain()

        app.row("Storefront").awaited()
        XCTAssertFalse(app.navigationBars["npm run dev"].exists)

        app.openTab("npm run dev", of: "Storefront")
        XCTAssertTrue((app.textViews["Message"].awaited().value as? String)?.lowercased().contains("run the tests") == true)
    }

    func testWhatWasCollapsedIsCollapsedAgain() {
        let app = XCUIApplication.launched(keeping: UUID().uuidString)

        app.row("Clients").awaited().tap()
        app.row("Payments API").awaitGone()

        app.launchAgain()

        app.row("Clients").awaited()
        XCTAssertFalse(app.row("Payments API").exists)
    }

    func testTheFormOfANewMachineIsThereAgainUntilItIsCancelled() {
        let app = XCUIApplication.launched(keeping: UUID().uuidString)

        app.row("Storefront").awaited()
        app.chooseFromMenu("Add Machine")
        app.textFields["Host"].awaited().tap()
        app.textFields["Host"].typeText("studio.local")
        app.textFields["User"].tap()
        app.textFields["User"].typeText("kim")

        app.launchAgain()

        app.navigationBars["New Machine"].awaited()
        XCTAssertEqual(app.textFields["Host"].value as? String, "studio.local")
        XCTAssertEqual(app.textFields["User"].value as? String, "kim")

        app.buttons["Cancel"].tap()
        app.navigationBars["New Machine"].awaitGone()

        app.launchAgain()

        app.row("Storefront").awaited()
        XCTAssertFalse(app.navigationBars["New Machine"].exists)
    }
}
