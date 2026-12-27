//
//  TerminalUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The menu of an open tab: a tab made beside it, a name, an icon and closing it.
@MainActor
final class TerminalUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testATabIsRenamedAndAnotherOpenedBesideIt() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.chooseFromMenu("Rename")

        let alert = app.alerts["Rename Tab"].awaited()

        alert.textFields.firstMatch.typeText("logs")
        alert.buttons["Rename"].tap()
        app.navigationBars["logs"].awaited()

        app.chooseFromMenu("New Tab")
        app.navigationBars["logs"].awaitGone()

        // The way back leads to the list, not to the tab before.
        app.navigationBars.buttons.firstMatch.tap()
        app.row("Storefront").awaited().tap()
        app.buttons["logs"].awaited()
    }

    func testClosingATabAsksOnlyWhileAProgramRuns() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.chooseFromMenu("Close Tab")
        app.row("Storefront").awaited()

        app.openTab("npm run dev", of: "Storefront")
        app.chooseFromMenu("Close Tab")
        app.staticTexts["Close “npm run dev”?"].awaited()
        app.buttons["Close"].firstMatch.tap()
        app.row("Storefront").awaited()
    }

    func testTheIconOfTheWorkspaceIsChosen() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.chooseFromMenu("Change Icon")
        app.navigationBars["Icon"].awaited().buttons["Default"].tap()
        app.navigationBars["Icon"].awaitGone()
        app.navigationBars["zsh"].awaited()
    }
}
