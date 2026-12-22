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

    func testATabDropsOntoAWorkspaceAndRowsStillDrag() {
        let demo = Demo()

        demo.app.staticTexts["tab 2"].click(forDuration: 0.2, thenDragTo: demo.title("w2"))
        demo.waitFor("dropped tab 2 on w2", in: "log")

        demo.drag("w2", to: demo.point("a1", below: Demo.halfRow))
        demo.waitFor("A(a1 w2 a2)")
        XCTAssertFalse(demo.log.contains("dropped tab 2 on a1"))
    }
}
