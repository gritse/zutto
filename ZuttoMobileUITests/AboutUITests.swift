//
//  AboutUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// "About Zutto", from the list's menu.
@MainActor
final class AboutUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTheMenuLeadsToTheVersionAndTheLicenses() {
        let app = XCUIApplication.launched()

        app.chooseFromMenu("About Zutto")
        app.navigationBars["About Zutto"].awaited()
        app.staticTexts["Version"].awaited()

        for page in ["Privacy Policy", "Support", "Source Code"] {
            app.descendants(matching: .any)[page].firstMatch.awaited()
        }

        app.buttons["Licenses"].tap()
        app.buttons["swift-nio"].awaited().tap()
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Apache License'")).firstMatch.awaited()

        app.navigationBars["swift-nio"].buttons.firstMatch.tap()
        app.navigationBars["Licenses"].awaited().buttons.firstMatch.tap()
        app.navigationBars["About Zutto"].awaited().buttons["Close"].tap()
        app.row("Storefront").awaited()
    }
}
