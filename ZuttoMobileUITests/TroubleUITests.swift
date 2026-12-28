//
//  TroubleUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// What the app says when something is wrong, on made-up machines.
@MainActor
final class TroubleUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// Another key than the trusted one may be somebody else's machine: there is no button
    /// that takes it.
    func testAMachineWithAnotherHostKeyCannotBeTrustedByATap() {
        let app = XCUIApplication.launched(on: "hostKeyChanged")

        app.buttons["Not Connected"].awaited().tap()
        app.buttons["Remove Machine…"].awaited()
        XCTAssertFalse(app.buttons["Trust and Log In"].exists)

        // It may have been another machine at the same address: asked again, and still no Trust.
        app.buttons["Try Again"].awaited().tap()
        app.buttons["Remove Machine…"].awaited()
        app.staticTexts["Not Connected"].awaited()
        XCTAssertFalse(app.buttons["Trust and Log In"].exists)

        app.buttons["Remove Machine…"].tap()
        app.staticTexts["Remove “Workshop”?"].awaited()
        app.buttons["Remove"].firstMatch.tap()
        app.buttons["Add a Machine"].awaited()
    }

    func testAKeyThatCannotBeUsedIsReplacedOnlyAfterAQuestion() {
        let app = XCUIApplication.launched(on: "keyUnusable")

        app.buttons["Not Connected"].awaited().tap()
        app.buttons["Make a New Key…"].awaited().tap()
        app.staticTexts["Make a new key?"].awaited()
        XCTAssertFalse(app.buttons["Copy Key"].exists)

        app.buttons["Make a New Key"].tap()
        app.buttons["Make a New Key…"].awaitGone()
    }

    /// Nothing else says it of a machine that is connected, whose tabs end once the app is left.
    func testAMachineThatEndsItsTabsAtLogoutSaysSoInItsHeader() {
        let app = XCUIApplication.launched(on: "troubles")

        app.row("noAnswer").awaited()
        app.reach(app.buttons["Programs may end when you leave Zutto"]).tap()
        app.navigationBars["endsAtLogout"].awaited()
        app.staticTexts["Connected"].awaited()
        app.staticTexts["Programs may end when you leave Zutto, This machine ends them when you log out."].awaited()
        app.links["Keep Them Running"].awaited()
    }

    func testEachChangeThatFailedIsSaidAndPutAway() {
        let app = XCUIApplication.launched(on: "failedChange")

        // The machine's own words, and then what failed on another one while that was up.
        app.alerts["Not Done"].awaited()

        let first = app.alerts["Not Done"].staticTexts.matching(NSPredicate(format: "label CONTAINS 'at most 256 sessions'")).firstMatch

        first.awaited()
        app.alerts["Not Done"].buttons["OK"].tap()
        first.awaitGone()

        app.alerts["Not Done"].awaited().buttons["OK"].tap()
        app.alerts["Not Done"].awaitGone()

        app.row("Storefront").awaited()
    }
}
