//
//  EditedMachineLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// A machine of the list is edited to another address, over real connections: the app lets go
/// of the old one, and what the person wrote and did not send waits for the computer it was
/// written for. They run with `ZuttoEngine/Tools/test-app.sh` alone, and are skipped otherwise.
@MainActor
final class EditedMachineLiveUITests: XCTestCase {
    private var machine: TestMachine?
    private var app: XCUIApplication?

    override func setUp() async throws {
        continueAfterFailure = false

        let machine = try TestMachine()

        machine.network("pass")
        self.machine = machine
    }

    /// A test that failed may leave the machine at another address, where no other test finds
    /// it: it is taken out, and the next test adds it.
    override func tearDown() async throws {
        guard let app, testRun?.hasSucceeded == false else {
            return
        }

        app.terminate()
        app.launch()

        if !app.buttons["Add a Machine"].waitForExistence(timeout: 5) {
            app.removeMachine()
        }
    }

    func testAtAnotherComputersAddressTheTextWaitsForItsOwnComputer() throws {
        let machine = try XCTUnwrap(machine)
        let other = try TestMachine(.other)
        let app = try XCUIApplication.launched(on: machine)
        let tab = machine.newName("tab")
        let elsewhere = other.newName("elsewhere")
        let written = machine.newName("written")

        // It starts the app twice, and XCTest can wait a minute for each menu after that.
        executionTimeAllowance = 600
        self.app = app
        try other.takeKeys(of: machine)
        try other.makeWorkspace(elsewhere)
        write("echo kept > \(written)", inANewTab: tab, on: machine, in: app)

        app.edit("Port", from: machine.port, to: other.port, whichShows: other.fingerprint)
        app.row(elsewhere).awaited()
        app.row(tab).awaitGone()
        machine.waitUntil("the app let go of the old address") { machine.connectionsOpen == 0 }

        // It is so in the next run, too, which has the text from the phone.
        app.terminate()
        app.launch()
        app.awaitList()
        app.row(elsewhere).awaited()
        XCTAssertFalse(app.row(tab).exists)

        app.edit("Port", from: other.port, to: machine.port, whichShows: machine.fingerprint)
        app.row(tab).awaited()
        app.row(elsewhere).awaitGone()
        other.waitUntil("the app let go of the other computer") { other.connectionsOpen == 0 }

        send("echo kept > \(written)", from: tab, in: app)
        machine.waitUntil("the text arrived") { machine.read(written) == "kept\n" }
    }

    func testUnderAnotherNameTheComputerKeepsItsTabsAndTheText() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let tab = machine.newName("tab")
        let written = machine.newName("written")

        self.app = app
        write("echo kept > \(written)", inANewTab: tab, on: machine, in: app)

        app.edit("Host", from: "127.0.0.1", to: "localhost", whichShows: machine.fingerprint)
        app.row(tab).awaited()
        machine.waitUntil("one connection is left") { machine.connectionsOpen == 1 }

        send("echo kept > \(written)", from: tab, in: app)
        machine.waitUntil("the text arrived") { machine.read(written) == "kept\n" }

        // As the other tests have it.
        app.navigationBars.buttons["BackButton"].tap()
        app.edit("Host", from: "localhost", to: "127.0.0.1", whichShows: machine.fingerprint)
        app.row(tab).awaited()
    }

    /// Opens a tab, writes in its field for a message, and goes back to the list.
    private func write(_ text: String, inANewTab tab: String, on machine: TestMachine, in app: XCUIApplication) {
        app.openNewTerminal(on: machine)
        app.renameOpenTab(tab)
        app.buttons["Write a Message"].tap()
        app.textViews["Message"].awaited().typeText(text)
        app.navigationBars.buttons["BackButton"].tap()
        app.row(tab).awaited()
    }

    /// Opens the tab, whose field has the text as one that was never sent, and sends it.
    private func send(_ text: String, from tab: String, in app: XCUIApplication) {
        app.row(tab).awaited().tap()
        XCTAssertEqual(app.textViews["Message"].awaited().value as? String, text)
        XCTAssertFalse(app.staticTexts["This may not have arrived."].exists)
        app.enabledButton("Send").awaited(within: 30).tap()
    }
}
