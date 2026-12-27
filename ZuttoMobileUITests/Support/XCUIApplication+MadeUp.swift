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

    /// Chooses from the list's menu.
    @MainActor
    func chooseFromListMenu(_ item: String) {
        buttons["More"].tap()
        buttons[item].tap()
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
