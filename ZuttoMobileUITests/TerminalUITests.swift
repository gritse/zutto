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

    func testTheCardsOpenMakeAndCloseTabs() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.buttons["Tabs"].awaited().tap()
        app.navigationBars["Storefront"].awaited()

        // Back to the tab before.
        app.buttons["Done"].awaited().tap()
        app.navigationBars["zsh"].awaited()

        // To another one.
        app.buttons["Tabs"].awaited().tap()
        app.card("npm run dev").awaited().tap()
        app.navigationBars["npm run dev"].awaited()

        // The one behind the cards closes: its neighbour takes its place.
        app.buttons["Tabs"].awaited().tap()
        app.buttons["Close npm run dev"].awaited().tap()
        app.staticTexts["Close “npm run dev”?"].awaited()
        app.buttons["Close"].firstMatch.tap()
        app.card("npm run dev").awaitGone()
        app.buttons["Done"].tap()
        app.navigationBars["zsh"].awaited()

        app.buttons["Tabs"].awaited().tap()
        app.buttons["New Tab"].awaited().tap()
        app.buttons["Tabs"].awaited()
        XCTAssertFalse(app.navigationBars["zsh"].exists)
    }

    func testACardIsClosedByASwipe() {
        let app = XCUIApplication.launched()

        app.openTab("claude", of: "Storefront")
        app.buttons["Tabs"].awaited().tap()

        // To the right nothing happens, neither to a card nor beside them: no way back to
        // the list, as from a terminal.
        app.card("zsh").awaited().swipeRight()
        app.navigationBars["Storefront"].swipeRight()
        app.card("zsh").awaited()

        // A program runs there: it is asked first, and the card stays.
        app.card("npm run dev").awaited().swipeLeft()
        app.staticTexts["Close “npm run dev”?"].awaited()
        app.buttons["Close"].firstMatch.tap()
        app.card("npm run dev").awaitGone()

        app.card("zsh").awaited().swipeLeft()
        app.card("zsh").awaitGone()
        app.buttons["Close claude"].awaited()
    }

    func testASwipeOnTheTitleLeadsToTheTabBesideIt() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")

        app.title("zsh").swipeRight()
        app.navigationBars["npm run dev"].awaited()

        app.title("npm run dev").swipeLeft()
        app.navigationBars["zsh"].awaited()

        // The last one: a quick swipe that goes too far makes no tab, a long one does.
        app.title("zsh").swipeLeft()
        app.navigationBars["zsh"].awaited()

        let title = app.title("zsh")

        title.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).press(
            forDuration: 0.05,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.1)),
            withVelocity: .slow,
            thenHoldForDuration: 0.2
        )
        app.navigationBars["zsh"].awaitGone()

        // The one before it is the one it was made from.
        app.navigationBars.staticTexts.firstMatch.swipeRight()
        app.navigationBars["zsh"].awaited()
    }

    func testTheRowOfKeysComesAndGoesWithTheKeyboard() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        XCTAssertFalse(app.buttons["Escape"].exists)

        app.textViews["Terminal"].awaited().tap()

        let control = app.buttons["Control"].awaited()

        // Held for one key, whichever it is.
        control.tap()
        XCTAssertTrue(control.isSelected)

        app.buttons["Tab"].tap()
        XCTAssertFalse(control.isSelected)

        XCTAssertTrue(app.buttons["Control C"].isHittable)

        // The rest of the keys is behind the edge.
        app.buttons["Tab"].swipeLeft()
        app.buttons["Tilde"].awaited().tap()

        app.buttons["Hide Keyboard"].tap()
        app.buttons["Hide Keyboard"].awaitGone()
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
