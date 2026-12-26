//
//  ClickTests.swift
//  SidebarOutlineUITests
//

import XCTest

/// Clicks on rows, which hold SwiftUI views that see the mouse first.
@MainActor final class ClickTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAClickSelectsAWorkspaceAndTogglesAFolder() {
        let demo = Demo()
        let before = demo.order

        demo.title("w2").click()
        demo.waitFor("selected w2", in: "log")
        XCTAssertEqual(demo.order, before)

        demo.title("A").click()
        demo.waitFor("A-(a1 a2)")
        demo.title("A").click()
        demo.waitFor("A(a1 a2)")
        XCTAssertFalse(demo.log.contains("selected A"))
    }

    /// Neither a click beside the rows nor one with ⌘ takes the highlight off.
    func testTheSelectedWorkspaceStaysSelected() {
        let demo = Demo(content: "plain")

        demo.title("w2").click()
        demo.waitFor("selected w2", in: "log")
        XCTAssertEqual(demo.selectedRows, ["w2"])

        demo.point("n2", below: 80).click()
        XCTAssertEqual(demo.selectedRows, ["w2"])

        XCUIElement.perform(withKeyModifiers: .command) {
            demo.title("w2").click()
        }
        XCTAssertEqual(demo.selectedRows, ["w2"])

        demo.title("w3").click()
        demo.waitFor("selected w3", in: "log")
        XCTAssertEqual(demo.selectedRows, ["w3"])
    }

    func testADoubleClickRenamesAWorkspaceAndTogglesAFolderTwice() {
        let demo = Demo()

        demo.title("A").doubleClick()
        demo.waitFor("collapsed A\nexpanded A", in: "log")

        demo.title("w2").doubleClick()
        XCTAssertTrue(demo.app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
    }

    /// With ⌥ the folders in it are collapsed and expanded too.
    func testAnOptionClickOnAHeaderFoldsItsFoldersToo() {
        let demo = Demo()

        demo.showArrow(of: "This Mac").optionClick()
        demo.waitFor("mac-(w1 A-(a1 a2) w2 C-(c1) w3 E-() w4 N-(N1-(n1) N2-() n2))")

        demo.showArrow(of: "This Mac").optionClick()
        demo.waitFor("mac(w1 A(a1 a2) w2 C(c1) w3 E() w4 N(N1(n1) N2() n2))")

        // Its name does the same.
        demo.title("This Mac").optionClick()
        demo.waitFor("mac-(w1 A-(a1 a2)")
    }

    func testAHeadersButtonsShowWithThePointer() {
        let demo = Demo()
        let button = demo.app.outlines.buttons["New Workspace"]

        XCTAssertFalse(button.exists)

        demo.title("This Mac").hover()
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.click()
        demo.waitFor("new workspace on mac", in: "log")

        demo.app.outlines.buttons["New Folder…"].click()
        demo.waitFor("new folder on mac", in: "log")

        // The group stays as it was.
        XCTAssertTrue(demo.order.hasPrefix("mac(w1"))

        demo.title("w3").hover()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }

    /// A click on it is the button's alone: the folder stays as it is, expanded or not.
    func testAFoldersButtonShowsWithThePointer() {
        let demo = Demo()
        let button = demo.app.outlines.buttons["New Workspace in Folder"]
        let before = demo.order
        let log = demo.log

        XCTAssertFalse(button.exists)

        for folder in ["A", "C"] {
            let row = demo.app.outlines.outlineRows.containing(.any, identifier: folder).firstMatch

            demo.title(folder).hover()
            XCTAssertTrue(row.buttons["New Workspace in Folder"].waitForExistence(timeout: 5))
            XCTAssertEqual(demo.app.outlines.buttons.matching(identifier: "New Workspace in Folder").count, 1)
            button.click()
            demo.waitFor("new workspace in \(folder)", in: "log")
        }

        XCTAssertEqual(demo.log, "\(log)\nnew workspace in A\nnew workspace in C")
        XCTAssertEqual(demo.order, before)

        demo.title("w3").hover()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }

    /// Two clicks on the button, and nothing of what a double click on a row does.
    func testADoubleClickOnAFoldersButtonIsTheButtonsAlone() {
        let demo = Demo()
        let before = demo.order
        let log = demo.log

        demo.title("A").hover()
        demo.app.outlines.buttons["New Workspace in Folder"].doubleClick()
        demo.waitFor("new workspace in A\nnew workspace in A", in: "log")

        XCTAssertFalse(demo.app.popovers.firstMatch.waitForExistence(timeout: 1))
        XCTAssertEqual(demo.log, "\(log)\nnew workspace in A\nnew workspace in A")
        XCTAssertEqual(demo.order, before)
    }

    /// A press on the button that goes elsewhere does nothing: it neither drags the folder
    /// nor collapses it.
    func testAPressOnAFoldersButtonThatMovesAwayDoesNothing() {
        let demo = Demo()
        let before = demo.order
        let log = demo.log

        demo.title("A").hover()
        demo.app.outlines.buttons["New Workspace in Folder"]
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.1, thenDragTo: demo.point("w2", below: Demo.halfRow), withVelocity: .default, thenHoldForDuration: 0.2)

        // The mouse is free again, and nothing was logged before this.
        demo.title("w1").click()
        demo.waitFor("selected w1", in: "log")
        XCTAssertEqual(demo.log, "\(log)\nselected w1")
        XCTAssertEqual(demo.order, before)

        // The same way from its name drags the folder.
        demo.drag("A", to: demo.point("w2", below: Demo.halfRow))
        demo.waitFor("mac(w1 w2 A(a1 a2)")
    }
}
