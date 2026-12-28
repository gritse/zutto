//
//  WindowCornerUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// Where the buttons at the bottom are: on an iPhone the last one is at the right, and on an
/// iPad all of them keep clear of the corner the system lays its own over (`WindowCorner`).
/// It says something else on each, so it is run on both.
@MainActor
final class WindowCornerUITests: XCTestCase {
    /// The width of the two buttons iPadOS 27.3 has there, side by side, with what is beside them.
    private static let taken: CGFloat = 130

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTheButtonsKeepClearOfTheSystems() {
        let app = XCUIApplication.launched()

        assertPlace(of: app.buttons["Add"].awaited(), in: app)
        app.buttons["Add"].tap()
        app.buttons["New Workspace"].awaited()
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        app.buttons["Add"].awaited()

        app.row("Storefront").awaited().tap()
        app.buttons["zsh"].awaited().tap()
        app.navigationBars["zsh"].awaited()
        app.buttons["Tabs"].awaited().tap()

        assertPlace(of: app.buttons["Done"].awaited(), in: app)
        app.buttons["Done"].tap()
        app.navigationBars["zsh"].awaited()
    }

    private func assertPlace(of button: XCUIElement, in app: XCUIApplication) {
        let corner = app.windows.firstMatch.frame.maxX - Self.taken

        if UIDevice.current.model == "iPad" {
            XCTAssertLessThan(button.frame.maxX, corner)
        } else {
            XCTAssertGreaterThan(button.frame.minX, corner)
        }
    }
}
