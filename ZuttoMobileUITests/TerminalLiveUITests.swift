//
//  TerminalLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// A tab's terminal on a real shell: what the row of keys sends, and what happens to a tab
/// that another Zutto shows or closes, or whose shell ends. They run with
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

        app.buttons["Show It Here"].tap()
        app.staticTexts["Shown in Another Zutto"].awaitGone(within: 20)
        app.textViews["Terminal"].awaited().tap()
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
}
