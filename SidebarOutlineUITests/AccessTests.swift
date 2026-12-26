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

    /// The button comes to the row with the pointer. What the row says otherwise, its count
    /// too, which the button is drawn in place of, stays.
    func testAFolderSaysTheSameUnderThePointer() {
        let demo = Demo(content: "looks")
        let folder = demo.app.outlines["Sidebar"].outlineRows.containing(.any, identifier: "Collapsed").firstMatch
        let before = texts(in: folder)

        XCTAssertTrue(before.contains { $0.contains("3") }, "\(before)")

        demo.title("Collapsed").hover()
        XCTAssertTrue(folder.buttons["New Workspace in Folder"].waitForExistence(timeout: 5))
        XCTAssertEqual(texts(in: folder), before)
    }

    private func texts(in row: XCUIElement) -> [String] {
        let texts = row.descendants(matching: .any).allElementsBoundByIndex
            .filter { $0.elementType != .button }
            .map { "\($0.elementType.rawValue) \($0.label) \($0.value ?? "")" }

        return texts.sorted()
    }
}
