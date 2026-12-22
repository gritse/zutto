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

    /// The popover points at the icon, and stays open while icons are tried.
    func testTheIconsPopover() {
        let demo = Demo()

        choose("Change Icon of w1…", from: demo.title("w1"), in: demo)

        let popover = demo.app.popovers.firstMatch

        XCTAssertTrue(popover.waitForExistence(timeout: 5))
        XCTAssertLessThan(popover.frame.minX, demo.title("w1").frame.maxX)

        popover.buttons["hammer"].click()
        demo.waitFor("icon hammer for w1", in: "log")
        popover.buttons["globe"].click()
        demo.waitFor("icon globe for w1", in: "log")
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
