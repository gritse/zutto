//
//  SidebarOutlineUITests.swift
//  SidebarOutlineUITests
//

import XCTest

@MainActor final class SidebarOutlineUITests: XCTestCase {
    func testTheDemoStarts() {
        let app = XCUIApplication()

        app.launch()

        XCTAssertTrue(app.staticTexts["order"].waitForExistence(timeout: 20))
    }
}
