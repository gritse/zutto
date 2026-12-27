//
//  XCUIApplication+MadeUp.swift
//  ZuttoMobileUITests
//

import XCTest

extension XCUIApplication {
    /// The app, started on made-up machines: a scene of the engine's by its name
    /// (`PreviewScene`). Every UI test starts it here and nowhere else, as the app
    /// without this argument has the person's own machines (`check.sh`).
    @MainActor
    static func launched(on scene: String = "everyday") -> XCUIApplication {
        let app = XCUIApplication()

        app.launchArguments = ["-preview", scene, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        return app
    }

    /// A row, or a machine's title, by the name it begins with: what a program does is
    /// said behind it.
    @MainActor
    func row(_ name: String) -> XCUIElement {
        descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ", "))
            .firstMatch
    }

    /// Chooses from the menu in the bar, the list's or an open tab's.
    @MainActor
    func chooseFromMenu(_ item: String) {
        buttons["More"].awaited().tap()
        buttons[item].awaited().tap()
    }

    /// The title of an open tab, which is said behind its icon.
    @MainActor
    func title(_ name: String) -> XCUIElement {
        navigationBars[name].descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", name))
            .firstMatch
    }

    /// Draws the title of an open tab to a place of the screen's width, from 0 to 1, far enough
    /// for the tab beside it to come. A swipe of the system's is short, and leads there only
    /// while it is quick, which it is not on a busy Mac.
    @MainActor
    func dragTitle(_ name: String, to place: CGFloat) {
        title(name).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.05,
            thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: place, dy: 0.1)),
            withVelocity: .slow,
            thenHoldForDuration: 0.2
        )
    }

    /// The card of a tab, by its name, which is said behind its icon.
    @MainActor
    func card(_ name: String) -> XCUIElement {
        buttons
            .matching(NSPredicate(format: "label CONTAINS %@ AND NOT label BEGINSWITH 'Close '", name))
            .firstMatch
    }

    /// Opens a tab of a workspace that has several.
    @MainActor
    func openTab(_ name: String, of workspace: String) {
        row(workspace).awaited().tap()
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.awaited().tap()
        navigationBars[name].awaited()
    }
}

extension XCUIElement {
    /// Waits for what the test goes on with.
    @MainActor @discardableResult
    func awaited(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(waitForExistence(timeout: 10), "\(self) did not come", file: file, line: line)

        return self
    }

    @MainActor
    func awaitGone(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForNonExistence(timeout: 10), "\(self) did not go", file: file, line: line)
    }
}
