//
//  MachineListUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The ways through the list of machines: a tab opened, a folder and a machine
/// collapsed, workspaces selected and closed, one edited, and one put in a new folder.
@MainActor
final class MachineListUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testATabIsOpenedFromTheMenuOfItsWorkspace() {
        let app = XCUIApplication.launched()

        app.row("Storefront").awaited().tap()
        app.buttons["zsh"].awaited().tap()
        app.navigationBars["zsh"].awaited()

        app.navigationBars.buttons.firstMatch.tap()
        app.row("Storefront").awaited()
    }

    /// A tap on a folder once ticked it instead.
    func testAFolderAndAMachineCollapseAndExpand() {
        let app = XCUIApplication.launched()

        app.row("Payments API").awaited()

        app.row("Clients").tap()
        app.row("Payments API").awaitGone()

        app.row("Clients").tap()
        app.row("Payments API").awaited()

        app.row("Workshop").tap()
        app.row("Storefront").awaitGone()

        app.row("Workshop").tap()
        app.row("Storefront").awaited()
    }

    /// Each puts another list in the place of this one, which began anew behind it.
    func testWhatIsCollapsedStaysSoBehindTheFilterAndEditing() {
        let app = XCUIApplication.launched()

        app.row("Clients").awaited().tap()
        app.row("Payments API").awaitGone()

        app.buttons["Filter"].tap()
        app.staticTexts["Needs You"].awaited()
        app.buttons["Filter"].tap()
        app.row("Storefront").awaited()
        XCTAssertFalse(app.row("Payments API").exists)

        app.chooseFromMenu("Edit")
        app.buttons["Edit Storefront"].awaited()
        app.buttons["Done"].tap()
        app.row("Storefront").awaited()
        XCTAssertFalse(app.row("Payments API").exists)

        app.row("Clients").tap()
        app.row("Payments API").awaited()
    }

    /// A folder was made, and nothing was seen of it.
    func testTheFilteredListMakesNoFolder() {
        let app = XCUIApplication.launched(on: "quiet")

        app.buttons["Add"].awaited().tap()
        app.buttons["New Folder"].awaited()
        app.closeMenu(with: "New Folder")

        app.buttons["Filter"].tap()
        app.staticTexts["Nothing Needs You"].awaited()
        app.buttons["Add"].tap()
        app.buttons["New Workspace"].awaited()
        XCTAssertFalse(app.buttons["New Folder"].exists)

        // It opens at once, and the list is filtered as before after it.
        app.buttons["New Workspace"].tap()
        app.textViews["Terminal"].awaited()
        app.navigationBars.buttons.firstMatch.tap()
        app.staticTexts["Nothing Needs You"].awaited()
    }

    func testTheFilterShowsWhatNeedsThePerson() {
        let app = XCUIApplication.launched(on: "needsYou")

        app.row("Storefront").awaited()
        app.buttons["Filter"].tap()

        app.staticTexts["Needs You"].awaited()
        app.row("Storefront").awaitGone()
        XCTAssertTrue(app.staticTexts["Failed"].exists)

        // What failed was looked at, and is no news any more.
        app.row("pytest").awaited().tap()
        app.navigationBars["pytest"].awaited()
        app.textViews["Terminal"].awaited()
        app.navigationBars.buttons.firstMatch.tap()

        app.staticTexts["Needs You"].awaited()
        app.staticTexts["Failed"].awaitGone()

        // What works is added, and stays chosen while the filter is off.
        XCTAssertFalse(app.staticTexts["Working"].exists)
        app.buttons["Filtered by"].tap()
        app.buttons["Working"].awaited().tap()
        app.row("npm run dev").awaited()

        // The menu stays for a second choice: a tap beside it closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.12)).tap()
        app.buttons["Working"].awaitGone()

        app.buttons["Filter"].tap()
        app.row("Storefront").awaited()
    }

    func testSelectedWorkspacesAreClosedAfterOneQuestion() {
        let app = XCUIApplication.launched()

        app.row("Storefront").awaited()
        app.chooseFromMenu("Select")

        app.row("Storefront").tap()
        app.row("Infra").tap()
        app.navigationBars["2 Selected"].awaited()

        app.buttons["Close"].tap()
        app.staticTexts["Close 2 workspaces?"].awaited()

        // The question's button came after the one that asked it.
        let close = app.buttons.matching(identifier: "Close")

        close.element(boundBy: close.count - 1).tap()

        app.row("Storefront").awaitGone()
        app.row("Infra").awaitGone()
        app.row("Clients").awaited()
    }

    func testAWorkspaceIsEditedInItsSheet() {
        let app = XCUIApplication.launched()

        app.row("Storefront").awaited()
        app.chooseFromMenu("Edit")

        app.buttons["Edit Storefront"].awaited().tap()
        app.navigationBars["Workspace"].awaited()

        let name = app.textFields["Name"]

        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Storefront".count) + "Shop")
        app.buttons["Pink"].tap()

        XCTAssertTrue(app.buttons["Pink"].isSelected)

        app.navigationBars["Workspace"].buttons["Save"].tap()
        app.buttons["Edit Shop"].awaited()

        app.buttons["Done"].tap()
        app.row("Shop").awaited()
        XCTAssertFalse(app.row("Storefront").exists)
    }

    func testAWorkspaceGoesIntoANewFolder() {
        let app = XCUIApplication.launched()

        app.row("Infra").awaited()

        app.buttons["Add"].tap()
        app.buttons["New Folder"].awaited().tap()
        app.buttons["Workshop"].firstMatch.awaited().tap()

        let alert = app.alerts["New Folder"].awaited()

        alert.textFields.firstMatch.typeText("Sites")
        alert.buttons["Create"].tap()
        app.row("Sites").awaited()

        // The menu of its tabs has what can be done with the workspace at its end.
        app.row("Infra").tap()
        app.buttons["Move to Folder"].awaited().tap()
        app.buttons["Sites"].firstMatch.awaited().tap()

        // It is in the folder: it goes when that is collapsed.
        app.row("Infra").awaited()
        app.row("Sites").tap()
        app.row("Infra").awaitGone()
    }

    /// As in the edited list: one tap more than the trouble's button away.
    func testAMachineInTroubleIsRemovedAfterAQuestion() {
        let app = XCUIApplication.launched(on: "loginRefused")

        app.buttons["Not Connected"].awaited().tap()
        app.buttons["Remove Machine…"].awaited().tap()
        app.staticTexts["Remove “Workshop”?"].awaited()

        // Nothing went yet.
        XCTAssertTrue(app.navigationBars["Workshop"].exists)

        app.buttons["Remove"].firstMatch.tap()
        app.buttons["Add a Machine"].awaited()
    }
}
