//
//  MenuTests.swift
//  SidebarOutlineUITests
//

import XCTest

/// The menus of the rows, with a right click.
@MainActor final class MenuTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAFoldersMenuOpensFromItsRow() {
        let demo = Demo()

        choose("Rename A…", from: demo.title("A"), in: demo)
        XCTAssertTrue(demo.app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
    }

    /// The menu is the row's under the pointer, and the selection stays.
    func testAWorkspaceThatIsNotSelectedOpensItsOwnMenu() {
        let demo = Demo()

        demo.title("w2").click()
        demo.waitFor("selected w2", in: "log")

        choose("Rename w1…", from: demo.title("w1"), in: demo)
        demo.waitFor("rename began w1", in: "log")
        XCTAssertFalse(demo.log.contains("selected w1"))
        XCTAssertEqual(demo.selectedRows, ["w2"])
    }

    func testAHeadersMenu() {
        let demo = Demo()

        choose("New Workspace on mac", from: demo.title("This Mac"), in: demo)
        demo.waitFor("new workspace on mac", in: "log")
        XCTAssertTrue(demo.order.hasPrefix("mac(w1"))
    }

    func testTheEmptySpaceBelowTheRows() {
        let demo = Demo(content: "plain")

        demo.point("n2", below: 80).rightClick()

        let item = demo.app.menuItems["New Folder…"]

        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.click()
        demo.waitFor("new folder", in: "log")
    }

    private func choose(_ name: String, from row: XCUIElement, in demo: Demo) {
        row.rightClick()

        let item = demo.app.menuItems[name]

        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.click()
    }
}
