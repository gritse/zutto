//
//  TerminalLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// A tab's terminal on a real shell: what the row of keys sends, and what happens to a tab
/// that another Zutto shows or closes, or whose shell or session ends. They run with
/// `ZuttoEngine/Tools/test-app.sh` alone, and are skipped otherwise.
@MainActor
final class TerminalLiveUITests: XCTestCase {
    private var machine: TestMachine?

    override func setUp() async throws {
        continueAfterFailure = false

        let machine = try TestMachine()

        machine.network("pass")
        self.machine = machine
    }

    func testEachKeyOfTheRowSendsWhatStandsOnIt() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let name = machine.newName("keys")

        app.openNewTerminal(on: machine)

        // It writes a line once that ends, with what is no character spelled out.
        app.typeText("cat -uvt > \(name)\n")

        // In the order they stand in, so that the row is scrolled one way. The keys for a page
        // are left out: they scroll a shell's screen, and are not sent.
        for key in ["Escape", "Tab", "Slash", "Vertical Bar", "Tilde", "Dash", "Home", "End"] {
            app.buttons[key].tap()
        }

        app.typeText("\n")
        machine.waitUntil("the keys arrived") { machine.read(name)?.hasSuffix("\n") == true }
        XCTAssertEqual(machine.read(name), "^[^I/|~-^[[H^[[F\n")

        // Control-C ends the program, and the shell takes a line again.
        app.buttons["Control C"].tap()
        app.proveTyping(on: machine, as: "after")
    }

    func testATabThatAnotherZuttoTookIsShownHereAgain() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)

        app.openNewTerminal(on: machine)
        app.proveTyping(on: machine, as: "before")

        try machine.takeLastSession()
        app.staticTexts["Shown in Another Zutto"].awaited(within: 20)

        let attaches = machine.attaches

        app.buttons["Show It Here"].tap()
        app.awaitInput(on: machine, after: attaches)
        app.proveTyping(on: machine, as: "after")
    }

    func testATabThatAnotherZuttoClosedLeavesTheScreen() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)

        app.openNewTerminal(on: machine)
        app.proveTyping(on: machine, as: "before")

        try machine.closeLastSession()
        app.textViews["Terminal"].awaitGone(within: 20)
        app.row(TestMachine.name).awaited()
    }

    func testATabWhoseShellWasLeftCloses() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)

        app.openNewTerminal(on: machine)
        app.proveTyping(on: machine, as: "before")
        app.typeText("exit\n")

        app.textViews["Terminal"].awaitGone(within: 20)
        app.row(TestMachine.name).awaited()
    }

    /// As when the machine restarted: what ran is gone, and the tab stays, with its name.
    func testATabWhoseSessionWasLostSaysSoAndIsStartedAgain() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let tab = machine.newName("lost")
        let shell = machine.newName("shell")

        app.openNewTerminal(on: machine)
        app.renameOpenTab(tab)
        loseTheSession(in: app)

        // It takes nothing, and is as it was after the person left it and came back: nothing is
        // started by itself.
        let attaches = machine.attaches

        XCTAssertFalse(app.enabledButton("Escape").exists)
        app.navigationBars.buttons["BackButton"].tap()
        app.row(tab).awaited().tap()
        app.staticTexts["Ended"].awaited()
        XCTAssertEqual(machine.attaches, attaches)

        // Another shell, in the same tab.
        app.buttons["Start Again"].tap()
        app.awaitInput(on: machine, after: attaches)
        XCTAssertFalse(app.staticTexts["Ended"].exists)
        app.navigationBars[tab].awaited()
        app.typeText("echo ${word:-new} > \(shell)\n")
        machine.waitUntil("another shell runs") { machine.read(shell) == "new\n" }
    }

    func testStartingAgainOnAMachineThatIsAwaySaysSoAndGoesOnceItIsBack() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let tab = machine.newName("lost")

        app.openNewTerminal(on: machine)
        app.renameOpenTab(tab)
        loseTheSession(in: app)

        machine.network("refuse")
        machine.network("cut")
        app.buttons["Start Again"].tap()

        let notice = app.alerts["Not Done"].awaited(within: 40)

        XCTAssertTrue(notice.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "“\(tab)” was not started again.")).firstMatch.exists)
        notice.buttons["OK"].tap()
        app.staticTexts["Ended"].awaited()

        let attaches = machine.attaches

        machine.network("pass")
        app.navigationBars.buttons["BackButton"].tap()
        app.row(TestMachine.name).awaited()
        app.awaitConnected()
        app.row(tab).awaited().tap()
        app.buttons["Start Again"].awaited().tap()
        app.awaitInput(on: machine, after: attaches)
        app.proveTyping(on: machine, as: "again")
    }

    /// Has the process end that has the open tab's session, which is the shell's parent.
    private func loseTheSession(in app: XCUIApplication) {
        app.typeText("word=old\n")
        app.typeText("kill -9 $PPID\n")
        app.staticTexts["Ended"].awaited(within: 30)
        app.staticTexts["This tab's session was lost: its machine restarted, or its process was ended."].awaited()
    }
}
