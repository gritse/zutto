//
//  UpdateTests.swift
//  SidebarOutlineUITests
//

import XCTest

/// What the person is in the middle of while the rows change, as other windows and the
/// programs in the tabs change them.
@MainActor final class UpdateTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testADragLandsWhereItWasLetGoWhileTheRowsChange() {
        let demo = Demo()

        demo.app.checkBoxes["Keep Updating"].click()
        demo.waitFor("new")

        demo.drag("w2", to: demo.point("w4", below: Demo.halfRow), holding: 1.5)
        demo.waitFor("w4 w2 N(")
    }

    func testADraggedRowGoesAway() {
        let demo = Demo()

        demo.app.buttons["Remove w2 Soon"].click()
        demo.drag("w2", to: demo.point("w4", below: Demo.halfRow), holding: 4)

        demo.waitFor("removed w2", in: "log")
        XCTAssertFalse(demo.log.contains("moved w2 into"))
        XCTAssertFalse(demo.title("w2").exists)

        // The list takes the next drag.
        demo.drag("w3", to: demo.point("w1", below: Demo.halfRow))
        demo.waitFor("mac(w1 w3 A(")
    }

    /// The rows slide for a quarter of a second, and change meanwhile.
    func testAnArrowFoldsItsFolderWhileTheRowsChange() {
        let demo = Demo()
        let arrow = demo.point("A", x: Demo.folderArrow)

        demo.app.checkBoxes["Keep Updating"].click()
        demo.waitFor("new")

        for _ in 0..<4 {
            arrow.click()
            demo.waitFor("A-(")
            arrow.click()
            demo.waitFor("A(")
        }

        XCTAssertEqual(demo.log.components(separatedBy: "collapsed A").count, 5)
        XCTAssertEqual(demo.log.components(separatedBy: "expanded A").count, 5)
    }

    func testARenameKeepsItsTextAndTheKeyboardWhileTheRowsChangeAndItsRowMoves() {
        let demo = Demo()

        demo.app.checkBoxes["Keep Updating"].click()
        demo.app.buttons["Move w1 Soon"].click()
        demo.title("w1").doubleClick()
        XCTAssertTrue(demo.app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
        demo.app.typeText("Wh")

        demo.waitFor("moved w1 onto A", in: "log")
        demo.app.typeText("ale\r")
        demo.waitFor("renamed w1 to Whale", in: "log")
        demo.waitFor("A(a1 a2 w1)")
        demo.waitFor("rename ended w1", in: "log")
        XCTAssertEqual(demo.log.components(separatedBy: "rename began").count, 2)
    }
}
