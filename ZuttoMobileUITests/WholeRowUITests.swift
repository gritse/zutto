//
//  WholeRowUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// Every row of the list takes a tap to its edges: one with a menu took it on its line of text alone. The room that a
/// row has around its text is the system's, and another iOS may give another.
@MainActor
final class WholeRowUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testARowWithAMenuTakesATapAtItsEdges() {
        let app = XCUIApplication.launched()

        // The second is in a folder, where the text begins further to the right.
        for name in ["Storefront", "Payments API", "Infra"] {
            openMenus(of: name, in: app) { $0.tap() }
        }
    }

    func testARowWithAMenuTakesATapAtItsEdgesInTheLargestText() {
        openMenus(of: "Storefront", in: .launched(textSize: "UICTContentSizeCategoryAccessibilityXXXL")) { $0.tap() }
    }

    func testARowWithAMenuIsHeldAtItsEdges() {
        openMenus(of: "Storefront", in: .launched()) { $0.press(forDuration: 0.8) }
    }

    func testARowWithOneTabTakesATapAtItsEdges() {
        let app = XCUIApplication.launched()

        for place in Self.edges {
            app.row("vim notes.md").awaited().coordinate(withNormalizedOffset: place).tap()
            app.navigationBars["vim notes.md"].awaited()
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    /// The menu of a row reaches over its edges, and the row beside it does not hear of it.
    func testATapBelowARowWithAMenuIsTheNextRows() {
        let app = XCUIApplication.launched()

        app.row("Payments API").awaited()

        // The folder is below one row with a menu and above another.
        for height in [0.03, 0.97] {
            app.row("Clients").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height)).tap()
            app.row("Payments API").awaitGone()
            XCTAssertFalse(app.buttons["Rename"].exists)

            app.row("Clients").tap()
            app.row("Payments API").awaited()
        }
    }

    func testARowIsSwipedAndTickedAtItsEdge() {
        let app = XCUIApplication.launched()
        let row = app.row("Infra").awaited()
        let edge = row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.06))

        edge.press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.06)))
        app.buttons["Close"].firstMatch.awaited()
        XCTAssertTrue(app.buttons["Rename"].firstMatch.exists)
        row.swipeRight()
        app.buttons["Close"].awaitGone()

        app.chooseFromMenu("Select")
        app.row("Infra").awaited().coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        app.navigationBars["1 Selected"].awaited()
    }

    /// Just inside each edge of a row, as parts of its size.
    private static let edges = [
        CGVector(dx: 0.5, dy: 0.04), CGVector(dx: 0.5, dy: 0.96),
        CGVector(dx: 0.01, dy: 0.5), CGVector(dx: 0.99, dy: 0.5),
    ]

    private func openMenus(of name: String, in app: XCUIApplication, by touch: (XCUICoordinate) -> Void) {
        for place in Self.edges {
            touch(app.row(name).awaited().coordinate(withNormalizedOffset: place))
            XCTAssertTrue(app.buttons["Rename"].waitForExistence(timeout: 5), "“\(name)” took nothing at \(place)")
            app.closeMenu(with: "Rename")
        }
    }
}
