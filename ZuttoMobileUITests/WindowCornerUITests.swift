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

    /// A run that failed while the iPad was turned leaves it so.
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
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

    /// Send was under the system's button once the keyboard was away. Only an iPad's keyboard has a key for that.
    /// Where a finger reaches it is not tried: a tap of the test's goes to Send whatever lies over it.
    func testSendKeepsClearOfTheSystemsWithoutAKeyboard() throws {
        try XCTSkipUnless(UIDevice.current.model == "iPad", "an iPhone's keyboard is not put away from the field")

        let app = XCUIApplication.launched()
        let send = app.buttons["Send"]
        let hide = app.keyboards.buttons.matching(NSPredicate(format: "label IN {'Hide keyboard', 'Dismiss'}")).firstMatch

        app.openTab("claude", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()
        app.textViews["Message"].awaited().typeText("look")

        let window = app.windows.firstMatch.frame

        // A Simulator with a keyboard of keys shows none, and its keys are below the screen then.
        if hide.waitForExistence(timeout: 5), hide.frame.maxY <= window.maxY {
            // As wide as the window over the keyboard, as on an iPhone.
            XCTAssertGreaterThan(send.awaited().frame.maxX, window.maxX - 20)
            hide.tap()
        }

        assertClear(of: Self.upright, send, in: app)
        XCTAssertGreaterThan(send.frame.maxX, window.maxX - 20)

        XCUIDevice.shared.orientation = .landscapeLeft
        assertClear(of: Self.turned, send, in: app)

        XCUIDevice.shared.orientation = .portrait
        assertClear(of: Self.upright, send, in: app)
    }

    /// Where the system's two buttons are, from the window's bottom right corner, as they were measured in iPadOS 27.3.
    private static let upright = [CGRect(x: -68, y: -68, width: 48, height: 48), CGRect(x: -132, y: -68, width: 48, height: 48)]
    private static let turned = [CGRect(x: -68, y: -68, width: 48, height: 48), CGRect(x: -68, y: -132, width: 48, height: 48)]

    private func assertClear(of buttons: [CGRect], _ button: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        let isClear = expectation(for: NSPredicate { _, _ in
            MainActor.assumeIsolated {
                let window = app.windows.firstMatch.frame

                return buttons.allSatisfy { !$0.offsetBy(dx: window.maxX, dy: window.maxY).intersects(button.frame) }
            }
        }, evaluatedWith: nil)

        XCTAssertEqual(XCTWaiter.wait(for: [isClear], timeout: 10), .completed, "\(button.frame) in \(app.windows.firstMatch.frame)", line: line)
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
