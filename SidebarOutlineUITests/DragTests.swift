//
//  DragTests.swift
//  SidebarOutlineUITests
//

import XCTest

/// Rows dragged with the mouse to each kind of place.
@MainActor final class DragTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testBetweenTwoRowsOfAFolder() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("a1", below: Demo.halfRow))
        demo.waitFor("mac(A(a1 w1 a2) w2")
    }

    func testOutOfAFolderBetweenTheGroupsRows() {
        let demo = Demo()

        demo.drag("a1", to: demo.point("w1", below: Demo.halfRow))
        demo.waitFor("mac(w1 a1 A(a2) w2")
    }

    func testOntoAnExpandedFolder() {
        let demo = Demo()

        demo.drag("w2", to: demo.point("A"))
        demo.waitFor("A(a1 a2 w2) C")
    }

    /// AppKit expands it for what was dropped, as in SwiftUI's list.
    func testOntoACollapsedFolder() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("C"))
        demo.waitFor("C(c1 w1)")
    }

    func testACollapsedFolderExpandsUnderARestingDragAndStaysExpanded() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("C"), holding: 2.5)
        demo.waitFor("C(c1 w1)")
        XCTAssertTrue(demo.title("c1").exists)
    }

    func testBelowAFoldersLastRowTheLevelFollowsThePointer() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("a2", x: Demo.insideFolder, below: Demo.halfRow))
        demo.waitFor("mac(A(a1 a2 w1) w2")

        demo.drag("w1", to: demo.point("w1", x: Demo.outsideFolder, below: Demo.halfRow))
        demo.waitFor("mac(A(a1 a2) w1 w2")
    }

    /// SwiftUI's list crashed the app at these places: under a collapsed folder and
    /// under an empty one, among the group's rows and inside a folder.
    func testUnderACollapsedFolderOfTheGroup() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("C", x: Demo.outsideFolder, below: Demo.halfRow))
        demo.waitFor("C-(c1) w1 w3")
    }

    func testUnderAnEmptyFolderOfTheGroup() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("E", x: Demo.outsideFolder, below: Demo.halfRow))
        demo.waitFor("E() w1 w4")

        demo.drag("w2", to: demo.point("E", x: Demo.insideFolder, below: Demo.halfRow))
        demo.waitFor("E(w2) w1 w4")
    }

    func testUnderACollapsedFolderInAFolder() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("N1", x: Demo.outsideFolder + 12, below: Demo.halfRow))
        demo.waitFor("N(N1-(n1) w1 N2() n2)")
    }

    func testUnderAnEmptyFolderInAFolder() {
        let demo = Demo()

        demo.drag("w1", to: demo.point("N2", x: Demo.outsideFolder + 12, below: Demo.halfRow))
        demo.waitFor("N(N1-(n1) N2() w1 n2)")

        demo.drag("w2", to: demo.point("N2", x: Demo.insideFolder + 12, below: Demo.halfRow))
        demo.waitFor("N(N1-(n1) N2(w2) w1 n2)")
    }

    func testAFolderAmongTheGroupsRows() {
        let demo = Demo()

        demo.drag("A", to: demo.point("w2", below: Demo.halfRow))
        demo.waitFor("mac(w1 w2 A(a1 a2) C-(c1)")

        demo.drag("C", to: demo.point("w1", below: -Demo.halfRow))
        demo.waitFor("mac(C-(c1) w1 w2 A(a1 a2)")
    }

    func testPlacesThatTakeNothing() {
        let demo = Demo()
        let before = demo.order

        // Into itself, into another group, and beside the list.
        demo.drag("A", to: demo.point("a1", below: Demo.halfRow))
        demo.drag("w1", to: demo.point("x1", below: Demo.halfRow))
        demo.drag("w1", to: demo.point("w1", x: 500))
        XCTAssertEqual(demo.order, before)

        // The mouse does drag.
        demo.drag("w1", to: demo.point("w2", below: Demo.halfRow))
        demo.waitFor("w2 w1 C")
    }

    func testWithoutHeaders() {
        let demo = Demo(content: "plain")

        demo.drag("w1", to: demo.point("w2", below: Demo.halfRow))
        demo.waitFor("mac(A(a1 a2) w2 w1 C")

        // The empty space below the rows is the end.
        demo.drag("w1", to: demo.point("n2", below: 80))
        demo.waitFor("n2) w1)")
    }
}
