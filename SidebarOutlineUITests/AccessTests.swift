//
//  AccessTests.swift
//  SidebarOutlineUITests
//

import XCTest

/// What VoiceOver finds in the outline. What it does with it, the menu of a row above all,
/// is tried with VoiceOver itself.
@MainActor final class AccessTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheOutlineItsRowsAndTheirNames() {
        let demo = Demo(content: "looks")
        let outline = demo.app.outlines["Sidebar"]

        XCTAssertTrue(outline.exists)
        XCTAssertEqual(outline.outlineRows.count, 15)

        let folder = outline.outlineRows.containing(.any, identifier: "Collapsed").firstMatch

        XCTAssertTrue(folder.exists)
        XCTAssertEqual(folder.disclosureTriangles.firstMatch.value as? Int, 0)

        folder.disclosureTriangles.firstMatch.click()
        XCTAssertTrue(demo.title("hidden").waitForExistence(timeout: 5))
        XCTAssertEqual(folder.disclosureTriangles.firstMatch.value as? Int, 1)
    }
}
