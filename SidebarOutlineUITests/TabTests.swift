//
//  TabTests.swift
//  SidebarOutlineUITests
//

import XCTest

/// Tabs dragged from beside the sidebar onto its rows.
@MainActor final class TabTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testATabDropsAnywhereOnAWorkspaceAndRowsStillDrag() {
        let demo = Demo()

        demo.dragTab(2, to: demo.point("w2"))
        demo.waitFor("dropped tab 2 on w2", in: "log")

        // At the row's margins, beside what it shows.
        demo.dragTab(1, to: demo.point("a1", x: 6))
        demo.waitFor("dropped tab 1 on a1", in: "log")
        demo.dragTab(3, to: demo.point("a1", x: 190, below: 12))
        demo.waitFor("dropped tab 3 on a1", in: "log")

        demo.drag("w2", to: demo.point("a1", below: Demo.halfRow))
        demo.waitFor("A(a1 w2 a2)")
        XCTAssertEqual(demo.log.components(separatedBy: "dropped").count, 4)
    }

    func testRowsThatTakeNoTab() {
        let demo = Demo()

        demo.title("w1").click()
        demo.waitFor("selected w1", in: "log")

        demo.dragTab(1, to: demo.point("This Mac"))
        demo.dragTab(1, to: demo.point("A"))
        demo.dragTab(1, to: demo.point("w1"))
        XCTAssertFalse(demo.log.contains("dropped"))

        // The mouse does drag.
        demo.dragTab(1, to: demo.point("w3"))
        demo.waitFor("dropped tab 1 on w3", in: "log")
    }

    func testATabLandsWhileTheRowsChange() {
        let demo = Demo()

        demo.app.checkBoxes["Keep Updating"].click()
        demo.waitFor("new")

        demo.dragTab(1, to: demo.point("a2"), holding: 1.5)
        demo.waitFor("dropped tab 1 on a2", in: "log")
    }

    /// The rows wait while a tab is over them, and no longer.
    func testTheRowsGoOnAfterATabThatNoneTook() {
        let demo = Demo()

        demo.dragTab(1, to: demo.point("This Mac"))
        demo.app.buttons["Update"].click()
        XCTAssertTrue(demo.title("new").waitForExistence(timeout: 5))
    }

    /// The way there goes over the rows, and out of the window at the bottom.
    func testTheRowsGoOnAfterATabWasLetGoOutsideTheWindow() {
        let demo = Demo()
        let window = demo.app.windows.firstMatch
        let outside = window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 1)).withOffset(CGVector(dx: 40, dy: 30))

        demo.dragTab(1, to: outside)
        demo.app.buttons["Update"].click()
        XCTAssertTrue(demo.title("new").waitForExistence(timeout: 5))
        XCTAssertFalse(demo.log.contains("dropped"))
    }

    func testACollapsedFolderExpandsUnderARestingTab() {
        let demo = Demo()

        demo.dragTab(1, to: demo.point("C"), holding: 2.5)
        demo.waitFor("C(c1)")
        XCTAssertFalse(demo.log.contains("dropped"))
    }
}
