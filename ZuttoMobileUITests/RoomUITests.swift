//
//  RoomUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The screens where there is little room, turned or with the largest text: what has to be
/// tapped can be tapped. Nothing is said of how they look.
@MainActor
final class RoomUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// A run that failed while the phone was turned leaves it so.
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testEverythingIsReachedWhenThePhoneIsTurned() {
        let welcome = XCUIApplication.launched(on: "firstLaunch")

        XCUIDevice.shared.orientation = .landscapeLeft
        welcome.reach(welcome.buttons["Add a Machine"])

        let app = XCUIApplication.launched(on: "quiet")

        app.row("Storefront").awaited()
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        walk(through: app)
    }

    func testEverythingIsReachedWithTheLargestText() {
        let largest = "UICTContentSizeCategoryAccessibilityXXXL"
        let welcome = XCUIApplication.launched(on: "firstLaunch", textSize: largest)

        welcome.reach(welcome.buttons["Add a Machine"])

        let app = XCUIApplication.launched(on: "quiet", textSize: largest)

        // As high as it is otherwise, the text would not be large.
        XCTAssertGreaterThan(app.row("Storefront").awaited().frame.height, 60)
        walk(through: app)
    }

    /// Through the list, its two modes, a workspace's sheet and a tab. On machines where
    /// nothing moves: a test waits a minute for a spinner before each tap on a menu.
    private func walk(through app: XCUIApplication) {
        // The list.
        app.reach(app.row("Storefront"))
        app.reach(app.buttons["Filter"])
        app.reach(app.buttons["Add"])
        app.reach(app.buttons["More"]).tap()

        for item in ["Select", "Edit", "Add Machine"] {
            app.reach(app.buttons[item])
        }

        // Selecting.
        app.buttons["Select"].tap()
        app.reach(app.buttons["Select All"]).tap()
        app.reach(app.buttons["Close"])
        app.reach(app.buttons["Done"]).tap()

        // Editing, with a sheet.
        app.reach(app.buttons["More"]).tap()
        app.reach(app.buttons["Edit"]).tap()
        app.reach(app.buttons["Remove Workshop"])
        app.reach(app.buttons["Close Storefront"])
        app.reach(app.buttons["Edit Storefront"]).tap()

        let bar = app.navigationBars["Workspace"].awaited()

        app.reach(app.textFields["Name"])
        app.reach(app.buttons["Pink"])
        app.reach(bar.buttons["Save"])
        app.reach(bar.buttons["Cancel"]).tap()
        app.reach(app.buttons["Done"]).tap()

        // A tab, its menu, its cards and its keys.
        app.reach(app.row("Storefront")).tap()
        app.reach(app.buttons["zsh"]).tap()
        app.navigationBars["zsh"].awaited()
        app.reach(app.buttons["More"]).tap()
        app.reach(app.buttons["Close Tab"])
        app.reach(app.buttons["New Tab"])
        app.closeMenu(with: "Close Tab")

        app.reach(app.buttons["Tabs"]).tap()
        app.reach(app.buttons["New Tab"])
        app.reach(app.card("vim src/cart/checkout.ts"))
        app.reach(app.buttons["Close vim src/cart/checkout.ts"])
        app.reach(app.buttons["Done"]).tap()

        app.reach(app.textViews["Terminal"]).tap()
        app.reach(app.buttons["Escape"].awaited())
        app.reach(app.buttons["Write a Message"])
        app.reach(app.buttons["Hide Keyboard"]).tap()
        app.buttons["Escape"].awaitGone()
        app.reach(app.navigationBars.buttons.firstMatch).tap()
        app.reach(app.row("Storefront"))
    }
}
