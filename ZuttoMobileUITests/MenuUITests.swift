//
//  MenuUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// What is done with a workspace and a folder from their menus, by a swipe and in the edited
/// list, on made-up machines.
@MainActor
final class MenuUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    // MARK: Workspaces

    func testAWorkspaceIsRenamedFromItsMenu() {
        let app = XCUIApplication.launched()

        app.row("Storefront").awaited().tap()
        app.buttons["Rename"].awaited().tap()
        app.answer("Rename Workspace", with: "Shop", over: "Storefront", by: "Rename")

        app.row("Shop").awaited()
        app.row("Storefront").awaitGone()
    }

    func testAWorkspaceMovesBetweenFoldersAndOutOfThem() {
        let app = XCUIApplication.launched()

        // From the outer folder into the one inside it, which hides it once collapsed.
        app.row("Payments API").awaited().tap()
        app.buttons["Move to Folder"].awaited().tap()
        app.buttons["Archive"].firstMatch.awaited().tap()

        app.row("Archive").awaited().tap()
        app.row("Payments API").awaitGone()
        app.row("Archive").tap()

        // And out: it stands behind the folder, still in the outer one.
        app.row("Payments API").awaited().tap()
        app.buttons["Remove from Folder"].awaited().tap()

        app.row("Archive").awaited().tap()
        app.row("Old site").awaitGone()
        app.row("Payments API").awaited()

        // Out of that one too: it stays when that is collapsed.
        app.row("Payments API").tap()
        app.buttons["Remove from Folder"].awaited().tap()
        app.row("Clients").awaited().tap()
        app.row("Archive").awaitGone()
        app.row("Payments API").awaited()
    }

    func testASwipeClosesAWorkspaceAndAsksOnlyWhileAProgramRuns() {
        let app = XCUIApplication.launched(on: "quiet")

        // An editor runs in one of its tabs. Cancelled, nothing is closed.
        app.swipeOpen("Storefront", to: "Close").tap()
        app.staticTexts["Close “Storefront”?"].awaited()
        app.cancelQuestion()
        app.staticTexts["Close “Storefront”?"].awaitGone()
        app.row("Storefront").awaited()

        app.swipeOpen("Notes", to: "Close").tap()
        app.row("Notes").awaitGone()
        XCTAssertFalse(app.staticTexts["Close “Notes”?"].exists)
        app.row("Storefront").awaited()
    }

    // MARK: Folders

    func testAFolderIsRenamedAndUngroupedFromItsMenu() {
        let app = XCUIApplication.launched()

        app.row("Clients").awaited().press(forDuration: 1)
        app.buttons["Rename"].awaited().tap()
        app.answer("Rename Folder", with: "Customers", over: "Clients", by: "Rename")
        app.row("Customers").awaited()

        // What was in it stays.
        app.row("Customers").press(forDuration: 1)
        app.buttons["Ungroup"].awaited().tap()
        app.row("Customers").awaitGone()
        app.row("Payments API").awaited()
        app.row("Archive").awaited()
    }

    func testAFolderIsUngroupedByASwipe() {
        let app = XCUIApplication.launched()

        app.swipeOpen("Clients", to: "Ungroup").tap()
        app.row("Clients").awaitGone()
        app.row("Payments API").awaited()
    }

    func testAFolderIsUngroupedInTheEditedListAfterAQuestion() {
        let app = XCUIApplication.launched()

        app.row("Clients").awaited()
        app.chooseFromMenu("Edit")

        app.buttons["Ungroup Clients"].awaited().tap()
        app.staticTexts["Ungroup “Clients”?"].awaited()
        app.cancelQuestion()
        app.buttons["Edit Clients"].awaited()

        app.buttons["Ungroup Clients"].tap()
        app.staticTexts["Ungroup “Clients”?"].awaited()
        app.buttons["Ungroup"].firstMatch.tap()
        app.buttons["Edit Clients"].awaitGone()
        app.buttons["Edit Payments API"].awaited()
    }

    // MARK: Several

    /// A folder ticks what is in it. Only a machine that is connected can be asked to close
    /// something.
    func testAllThatCanBeClosedIsSelectedAndNothingClosesWhenCancelled() {
        let app = XCUIApplication.launched()

        app.row("Clients").awaited()
        app.chooseFromMenu("Select")

        app.row("Clients").tap()
        app.navigationBars["2 Selected"].awaited()

        // Unticked again only because Select All leaves out today what is in a folder that is
        // ticked. That is a fault, and not how it should be: this goes once it is mended.
        app.row("Clients").tap()
        app.navigationBars["0 Selected"].awaited()

        // The laptop that is not reached has one more.
        app.buttons["Select All"].tap()
        app.navigationBars["5 Selected"].awaited()

        app.buttons["Close"].tap()
        app.staticTexts["Close 5 workspaces?"].awaited()
        app.cancelQuestion()
        app.navigationBars["5 Selected"].awaited()

        app.buttons["Deselect All"].tap()
        app.navigationBars["0 Selected"].awaited()
        XCTAssertFalse(app.buttons["Close"].isEnabled)

        app.buttons["Done"].tap()
        app.row("Storefront").awaited()
        app.row("Payments API").awaited()
    }

    // MARK: The filter

    /// What a machine has that is not reached is not known, and is not shown as if it were.
    func testTheFilterSaysThatAMachineIsAway() {
        let app = XCUIApplication.launched(on: "notReached")

        app.row("Storefront").awaited()
        app.buttons["Filter"].tap()

        app.staticTexts["Nothing Needs You"].awaited()
        XCTAssertTrue(app.staticTexts["Not every machine is connected."].exists)
        XCTAssertFalse(app.staticTexts["Needs You"].exists)

        // Neither with everything chosen.
        app.buttons["Filtered by"].tap()
        app.buttons["Working"].awaited().tap()
        app.buttons["Idle"].tap()
        app.staticTexts["No Tabs"].awaited()
        XCTAssertFalse(app.row("npm run dev").exists)
    }

    func testTheFilterSaysNothingOfMachinesThatAreAllThere() {
        let app = XCUIApplication.launched(on: "quiet")

        app.row("Storefront").awaited()
        app.buttons["Filter"].tap()
        app.staticTexts["Nothing Needs You"].awaited()
        XCTAssertFalse(app.staticTexts["Not every machine is connected."].exists)
    }
}
