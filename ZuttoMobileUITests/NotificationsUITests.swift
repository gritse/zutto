//
//  NotificationsUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The screen about notifications, on made-up machines whose person allows them or does not.
@MainActor
final class NotificationsUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func opened(on scene: String) -> XCUIApplication {
        let app = XCUIApplication.launched(on: scene)

        app.chooseFromMenu("Notifications")
        app.navigationBars["Notifications"].awaited()

        return app
    }

    private func turnOn(in app: XCUIApplication) {
        let on = app.switches["When a Tab Needs You"].awaited()

        XCTAssertEqual(on.value as? String, "0")
        on.switches.firstMatch.tap()
        app.switches["Also When One Failed"].awaited()
        XCTAssertEqual(on.value as? String, "1")
    }

    private func text(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testTheyAreTurnedOnAndEachMachineSaysWhereItStands() {
        let app = opened(on: "notifications")

        text("Your machines encrypt it.", in: app).awaited()
        turnOn(in: app)

        for state in ["Turns on at the next connection", "Update Zutto there", "It cannot reach Zutto’s push server"] {
            text(state, in: app).awaited()
        }

        XCTAssertFalse(text("Your machines encrypt it.", in: app).exists)

        // Two of the four tell this phone, and one of them reaches the server.
        XCTAssertTrue(app.buttons["Test Attic"].isEnabled)
        XCTAssertFalse(app.buttons["Test Laptop"].exists)
        XCTAssertFalse(app.buttons["Test Workshop"].exists)
        app.buttons["Test Studio"].tap()
        text("It arrived.", in: app).awaited()

        app.navigationBars["Notifications"].buttons["Close"].tap()
        app.navigationBars["Notifications"].awaitGone()

        // It stays as it was left, and goes off again.
        app.chooseFromMenu("Notifications")

        let on = app.switches["When a Tab Needs You"].awaited()

        XCTAssertEqual(on.value as? String, "1")
        on.switches.firstMatch.tap()
        text("Your machines encrypt it.", in: app).awaited()
        XCTAssertFalse(app.buttons["Test Studio"].exists)
    }

    /// The page of a Debug build: a rule is changed, the machine hears it, everything goes back, and
    /// a machine's log is read.
    func testRulesAreChangedAndALogIsRead() {
        let app = opened(on: "notifications")

        turnOn(in: app)

        let page = app.navigationBars["Rules and Log"]

        app.buttons["Rules and Log"].awaited().tap()
        page.awaited()
        XCTAssertFalse(app.buttons["Back to the Usual"].isEnabled)

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'One Finished'")).firstMatch.awaited().tap()

        let event = app.navigationBars["One Finished"].awaited()

        // The first of the two: what becomes of it while the person is at a Mac.
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Waits Until You Leave' OR value CONTAINS 'Waits Until You Leave'")).firstMatch.awaited().tap()
        app.buttons["Never Comes"].awaited().tap()
        text("Never Comes", in: app).awaited()
        event.buttons.firstMatch.tap()

        page.awaited()
        XCTAssertTrue(app.buttons["Back to the Usual"].isEnabled)
        app.buttons["Back to the Usual"].tap()
        XCTAssertFalse(app.buttons["Back to the Usual"].isEnabled)

        // The list behind the sheet has a "Studio", too.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Studio' AND label CONTAINS 'these rules'")).firstMatch.awaited().tap()
        app.navigationBars["Studio"].awaited()
        text("“claude” needs you: phone 5C0D1E2F is told now", in: app).awaited()
        XCTAssertTrue(app.buttons["Copy"].isEnabled)
    }

    /// What was written last is what the person looks for, also when the text is large.
    func testALogOpensAtItsNewestLine() {
        for size in [nil, "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = XCUIApplication.launched(on: "notifications", textSize: size)

            app.chooseFromMenu("Notifications")
            app.reach(app.switches["When a Tab Needs You"]).switches.firstMatch.tap()
            app.switches["Also When One Failed"].awaited()
            app.reach(app.buttons["Rules and Log"]).tap()
            app.navigationBars["Rules and Log"].awaited()
            app.reach(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Studio' AND label CONTAINS 'these rules'")).firstMatch).tap()
            app.navigationBars["Studio"].awaited()

            let screen = app.frame
            let newest = text("which hands it to the phone", in: app).awaited().frame
            let oldest = text("last input 0 s ago", in: app).awaited().frame

            XCTAssertLessThanOrEqual(newest.maxY, screen.maxY, "\(size ?? "usual")")
            XCTAssertGreaterThan(newest.maxY, screen.midY, "\(size ?? "usual")")
            XCTAssertLessThan(oldest.maxY, 0, "\(size ?? "usual"): the log is no longer than the screen")
        }
    }

    /// Its rows come and go with the switch, also right after one of their menus was open.
    func testARuleOfItsOwnComesAndGoes() {
        let app = opened(on: "notifications")

        turnOn(in: app)
        app.buttons["Rules and Log"].awaited().tap()
        app.navigationBars["Rules and Log"].awaited()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'One Finished'")).firstMatch.awaited().tap()
        app.navigationBars["One Finished"].awaited()

        let own = app.switches["Rule of Its Own"].firstMatch.awaited()
        let front = app.switches["Only with Zutto in Front"].firstMatch
        let time = app.buttons["2 min"].firstMatch

        for round in 1 ... 4 {
            own.tap()
            front.awaited()

            if round.isMultiple(of: 3) {
                time.awaited().tap()
                app.buttons["30 min"].firstMatch.awaited().tap()
                app.buttons["30 min"].firstMatch.awaited().tap()
                app.buttons["2 min"].firstMatch.awaited().tap()
            }

            if round.isMultiple(of: 2) {
                // It lies over the switch, and a tap beside it takes it away.
                time.awaited().tap()
                app.buttons["30 min"].firstMatch.awaited()
                app.navigationBars["One Finished"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }

            own.tap()
            front.awaitGone()
        }

        XCTAssertEqual(app.state, .runningForeground)
    }

    func testWhoRefusedThemIsLedToTheSettings() {
        let app = opened(on: "notificationsDenied")

        turnOn(in: app)
        text("Notifications are turned off for Zutto in Settings.", in: app).awaited()
        XCTAssertTrue(app.buttons["Open Settings"].isHittable)

        // Nothing can arrive, so no machine is said to be on.
        XCTAssertFalse(app.staticTexts["Machines"].exists)
        XCTAssertFalse(app.buttons["Test Studio"].exists)
    }

    /// The line on "Connected" leads there and back.
    func testWhoAddedAMachineIsToldOfThem() {
        let app = XCUIApplication.launched(on: "quiet")
        let line = app.buttons["Notifications: get told when a tab needs you"]

        app.chooseFromMenu("Add Machine")
        app.textFields["Host"].awaited().tap()
        app.textFields["Host"].typeText("attic.local")
        app.textFields["User"].tap()
        app.textFields["User"].typeText("robin")
        app.navigationBars["New Machine"].buttons["Add"].tap()
        app.buttons["Trust and Log In"].awaited().tap()

        line.awaited().tap()
        turnOn(in: app)
        app.navigationBars["Notifications"].buttons["Close"].tap()

        app.staticTexts["Connected"].awaited()
        line.awaitGone()
        app.buttons["Done"].tap()
        app.row("attic.local").awaited()
    }

    /// The app starts for it: the first screen has the tab, and the way back leads to the list.
    func testANotificationThatWasTappedOpensItsTab() {
        let app = XCUIApplication.launched(on: "notificationTapped")

        app.textViews["Terminal"].awaited()
        app.navigationBars.buttons.firstMatch.tap()
        app.row("Studio").awaited()
    }

    func testTheDemoSaysThatItSendsNothing() {
        let app = XCUIApplication.launched(on: "firstLaunch")

        app.buttons["Try the Demo"].awaited().tap()
        app.chooseFromMenu("Notifications")

        text("This is the demo", in: app).awaited()
        XCTAssertFalse(app.switches["When a Tab Needs You"].awaited().isEnabled)
    }
}
