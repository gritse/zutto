//
//  RoomUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The screens where there is little room, turned or with the largest text: what has to be
/// tapped can be tapped. Nothing is said of how they look.
///
/// All but the first are slow and answer otherwise only when a screen's layout changes, so
/// they are skipped unless the environment has `ZUTTO_ROOM`, as `check.sh` says it, or
/// whoever runs them (`TEST_RUNNER_ZUTTO_ROOM=1` before `xcodebuild`).
@MainActor
final class RoomUITests: XCTestCase {
    /// Where there is little room for what.
    private enum Room {
        case turned, largestText
    }

    private static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// A run that failed while the phone was turned leaves it so.
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testTheListIsReachedWithTheLargestText() {
        let app = XCUIApplication.launched(on: "quiet", textSize: Self.largestText)

        // As high as it is otherwise, the text would not be large.
        XCTAssertGreaterThan(app.row("Storefront").awaited().frame.height, 60)

        app.reach(app.row("Storefront"))
        app.reach(app.buttons["Add"])
        app.reach(app.buttons["More"])
    }

    // MARK: Turned

    func testWelcomeAndListAreReachedWhenThePhoneIsTurned() throws { try welcomeAndList(.turned) }
    func testSelectingAndEditingAreReachedWhenThePhoneIsTurned() throws { try selectingAndEditing(.turned) }
    func testATabAndItsMenuAreReachedWhenThePhoneIsTurned() throws { try tabAndMenu(.turned) }
    func testCardsAndKeysAreReachedWhenThePhoneIsTurned() throws { try cardsAndKeys(.turned) }

    // MARK: With the largest text

    func testWelcomeAndListAreReachedWithTheLargestText() throws { try welcomeAndList(.largestText) }
    func testSelectingAndEditingAreReachedWithTheLargestText() throws { try selectingAndEditing(.largestText) }
    func testATabAndItsMenuAreReachedWithTheLargestText() throws { try tabAndMenu(.largestText) }
    func testCardsAndKeysAreReachedWithTheLargestText() throws { try cardsAndKeys(.largestText) }

    // MARK: The walks

    private func welcomeAndList(_ room: Room) throws {
        let welcome = try launched(on: "firstLaunch", with: room)

        welcome.reach(welcome.buttons["Add a Machine"])

        let app = try launched(on: "quiet", with: room)

        app.reach(app.row("Storefront"))
        app.reach(app.buttons["Filter"])
        app.reach(app.buttons["Add"])
        app.reach(app.buttons["More"]).tap()

        for item in ["Select", "Edit", "Add Machine"] {
            app.reach(app.buttons[item])
        }
    }

    private func selectingAndEditing(_ room: Room) throws {
        let app = try launched(on: "quiet", with: room)

        app.reach(app.buttons["More"]).tap()
        app.reach(app.buttons["Select"]).tap()
        app.reach(app.buttons["Select All"]).tap()
        app.reach(app.buttons["Close"])
        app.reach(app.buttons["Done"]).tap()

        app.reach(app.buttons["More"]).tap()
        app.reach(app.buttons["Edit"]).tap()
        app.reach(app.buttons["Remove Workshop"])
        app.reach(app.buttons["Close Storefront"])
        app.reach(app.buttons["Edit Storefront"]).tap()

        let bar = app.navigationBars["Workspace"].awaited()

        app.reach(app.textFields["Name"])
        app.reach(app.buttons["Pink"])
        app.reach(bar.buttons["Save"])
        app.reach(bar.buttons["Cancel"]).tap()
        app.reach(app.buttons["Done"])
    }

    private func tabAndMenu(_ room: Room) throws {
        let app = try openTab(with: room)

        app.reach(app.buttons["More"]).tap()
        app.reach(app.buttons["Close Tab"])
        app.reach(app.buttons["New Tab"])
        app.closeMenu(with: "Close Tab")

        app.reach(app.navigationBars.buttons.firstMatch).tap()
        app.reach(app.row("Storefront"))
    }

    private func cardsAndKeys(_ room: Room) throws {
        let app = try openTab(with: room)

        app.reach(app.buttons["Tabs"]).tap()
        app.reach(app.buttons["New Tab"])
        app.reach(app.card("vim src/cart/checkout.ts"))
        app.reach(app.buttons["Close vim src/cart/checkout.ts"])
        app.reach(app.buttons["Done"]).tap()

        app.reach(app.textViews["Terminal"]).tap()
        app.reach(app.buttons["Escape"].awaited())
        app.reach(app.buttons["Write a Message"])
        app.reach(app.buttons["Hide Keyboard"]).tap()
        app.buttons["Escape"].awaitGone()
    }

    private func openTab(with room: Room) throws -> XCUIApplication {
        let app = try launched(on: "quiet", with: room)

        app.reach(app.row("Storefront")).tap()
        app.reach(app.buttons["zsh"]).tap()
        app.navigationBars["zsh"].awaited()

        return app
    }

    /// The app on machines where nothing moves: a test waits a minute for a spinner before
    /// each tap on a menu. It comes back once there is as little room as was asked for.
    private func launched(on scene: String, with room: Room) throws -> XCUIApplication {
        guard ProcessInfo.processInfo.environment["ZUTTO_ROOM"] != nil else {
            throw XCTSkip("slow: run with TEST_RUNNER_ZUTTO_ROOM=1, as ZuttoMobile/check.sh does")
        }

        let app = XCUIApplication.launched(on: scene, textSize: room == .largestText ? Self.largestText : nil)

        if room == .turned {
            XCUIDevice.shared.orientation = .landscapeLeft

            let turned = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in app.frame.width > app.frame.height },
                object: nil
            )

            XCTAssertEqual(XCTWaiter().wait(for: [turned], timeout: 10), .completed, "the phone did not turn")
        }

        return app
    }
}
