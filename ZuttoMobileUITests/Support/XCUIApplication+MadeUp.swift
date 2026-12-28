//
//  XCUIApplication+MadeUp.swift
//  ZuttoMobileUITests
//

import XCTest

extension XCUIApplication {
    /// The app, started on made-up machines: a scene of the engine's by its name
    /// (`PreviewScene`). Every UI test starts it here and nowhere else, as the app
    /// without this argument has the person's own machines (`check.sh`), but for those that
    /// connect for real, to a machine of the tests' own (`launched(on: TestMachine)`).
    ///
    /// - Parameter name: What was not finished is kept under this name, for `launchAgain`: on
    ///   the machines of every day, whatever scene is given.
    @MainActor
    static func launched(on scene: String = "everyday", textSize: String? = nil, keeping name: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()

        app.launchArguments = ["-preview", scene, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

        if let name {
            app.launchArguments += ["-keeping", name]
        }

        if let textSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize]
        }

        app.launch()

        return app
    }

    /// The person leaves the app, iOS ends it (`EndedWhileAway`), and the person opens it again.
    @MainActor
    func launchAgain() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(wait(for: .notRunning, timeout: 60))
        launch()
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

    /// Fills the form for the first machine in and sends it.
    @MainActor
    func sendNewMachine() {
        buttons["Add a Machine"].awaited().tap()
        textFields["Host"].awaited().tap()
        textFields["Host"].typeText("studio.local")
        textFields["User"].tap()
        textFields["User"].typeText("kim")
        navigationBars["New Machine"].buttons["Add"].tap()
    }

    /// Types a name into an alert's field, in place of the one that is there, and answers it.
    @MainActor
    func answer(_ title: String, with text: String, over old: String, by button: String) {
        let alert = alerts[title].awaited()
        let field = alert.textFields.firstMatch

        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
        XCTAssertEqual(field.value as? String, text)
        alert.buttons[button].tap()
    }

    /// Swipes a row to the left, and hands back one of its buttons.
    @MainActor
    func swipeOpen(_ name: String, to button: String) -> XCUIElement {
        row(name).awaited().swipeLeft()

        return buttons[button].firstMatch.awaited()
    }

    /// Leaves a question unanswered, as a tap beside it does.
    ///
    /// - Parameter height: Where nothing of the question is, as a part of the screen's height.
    @MainActor
    func cancelQuestion(at height: CGFloat = 0.12) {
        let cancel = buttons["Cancel"].firstMatch

        if cancel.exists {
            cancel.tap()
        } else {
            coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height)).tap()
        }
    }

    /// Closes a menu that is open, by a tap beside it.
    @MainActor
    func closeMenu(with item: String) {
        coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.95)).tap()
        buttons[item].awaitGone()
    }

    /// Something that has to be there to be tapped, at once or after the screen was scrolled.
    @MainActor @discardableResult
    func reach(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        _ = element.waitForExistence(timeout: 5)

        for _ in 0..<8 where !(element.exists && element.isHittable) {
            swipeUp(velocity: .slow)
        }

        for _ in 0..<12 where !(element.exists && element.isHittable) {
            swipeDown(velocity: .slow)
        }

        XCTAssertTrue(element.exists && element.isHittable, "\(element) cannot be tapped", file: file, line: line)

        return element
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
    /// while it is quick, which it is not on a busy Mac. One that makes a tab has a longer way, from the title's end.
    @MainActor
    func dragTitle(_ name: String, from start: CGFloat = 0.5, to place: CGFloat) {
        title(name).coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.5)).press(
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
    func awaited(within seconds: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(waitForExistence(timeout: seconds), "\(self) did not come", file: file, line: line)

        return self
    }

    @MainActor
    func awaitGone(within seconds: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForNonExistence(timeout: seconds), "\(self) did not go", file: file, line: line)
    }
}
