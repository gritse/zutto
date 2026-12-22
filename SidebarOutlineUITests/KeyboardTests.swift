//
//  KeyboardTests.swift
//  SidebarOutlineUITests
//

import XCTest

/// Whatever the person does in the sidebar, what they type goes where it went before, as
/// to Zutto's terminal.
@MainActor final class KeyboardTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheKeyboardStaysWhereItIs() {
        let demo = Demo()
        let field = demo.app.textFields["typed"]
        var typed = ""

        func type(_ text: String, line: UInt = #line) {
            demo.app.typeText(text)
            typed += text
            XCTAssertEqual(field.value as? String, typed, line: line)
        }

        field.click()
        type("a")

        demo.title("w2").click()
        type("b")

        demo.title("A").click()
        demo.point("C", x: Demo.folderArrow).click()
        type("c")

        demo.title("This Mac").click()
        demo.waitFor("mac-(")
        demo.title("This Mac").click()
        demo.waitFor("mac(")
        type("d")

        demo.title("w1").rightClick()
        XCTAssertTrue(demo.app.menuItems["Rename w1…"].waitForExistence(timeout: 5))
        demo.app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(demo.app.menuItems["Rename w1…"].waitForNonExistence(timeout: 5))
        type("e")

        demo.drag("w1", to: demo.point("w2", below: Demo.halfRow))
        demo.waitFor("w2 w1 C")
        type("f")

        // The arrows, Return and letters do nothing in the sidebar.
        demo.app.typeKey(.downArrow, modifierFlags: [])
        demo.app.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(demo.selectedRows, ["w2"])
        XCTAssertFalse(demo.log.contains("rename began"))
    }

    func testTheKeyboardComesBackFromARename() {
        let demo = Demo()
        let field = demo.app.textFields["typed"]

        field.click()
        demo.app.typeText("a")

        demo.title("w1").doubleClick()
        XCTAssertTrue(demo.app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
        demo.app.typeText("Whale\r")
        demo.waitFor("rename ended w1", in: "log")
        XCTAssertTrue(demo.app.popovers.firstMatch.waitForNonExistence(timeout: 5))

        // Over the "a", which a text field selects as the keyboard comes to it.
        demo.app.typeText("b")
        XCTAssertEqual(field.value as? String, "b")
    }
}
