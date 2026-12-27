//
//  ConnectionLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The app over a real connection that comes and goes: a machine added, a tab typed into, the
/// network cut, frozen and refused, the app left. They run with
/// `ZuttoEngine/Tools/test-app.sh` alone, which starts the machine, and are skipped otherwise.
@MainActor
final class ConnectionLiveUITests: XCTestCase {
    private var machine: TestMachine?

    /// The keys a test took away from the machine, until they are back.
    private var forgotten: String?

    override func setUp() async throws {
        continueAfterFailure = false

        let machine = try TestMachine()

        machine.network("pass")
        self.machine = machine
    }

    /// A test that failed leaves the network and the keys as they were then.
    override func tearDown() async throws {
        machine?.network("pass")

        if let forgotten {
            try machine?.take(keys: forgotten)
        }
    }

    func testAMachineIsAddedRemovedAndAddedAgain() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)

        app.chooseFromMenu("Edit")
        app.buttons["Remove \(TestMachine.name)"].awaited().tap()
        app.staticTexts["Remove “\(TestMachine.name)”?"].awaited()
        app.buttons["Remove"].firstMatch.tap()

        // The app is as it was before its first machine, and keeps no connection to it.
        app.buttons["Add a Machine"].awaited()
        machine.waitUntil("the connection went with the machine") { machine.connectionsOpen == 0 }

        // Its host key went too: it is asked for anew.
        try app.addFirst(machine)
        app.awaitConnected()

        // It is still there after the app was ended.
        app.terminate()
        app.launch()
        app.row(TestMachine.name).awaited()
        app.awaitConnected()
    }

    func testATabOpensTakesTypingAndIsThereAgain() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let name = machine.newName("tab")
        let kept = machine.newName("kept")

        app.openNewTerminal(on: machine)
        app.typeText("word=kept\n")
        app.proveTyping(on: machine, as: "typed")

        // The machine keeps the name, by which the list has it.
        app.chooseFromMenu("Rename")

        let alert = app.alerts["Rename Tab"].awaited()

        alert.textFields.firstMatch.typeText(name)
        alert.buttons["Rename"].tap()
        app.navigationBars[name].awaited()

        // Back to the list, and in again: the same shell.
        let attaches = machine.attaches

        app.navigationBars.buttons.firstMatch.tap()
        app.row(name).awaited().tap()
        app.navigationBars[name].awaited()
        app.awaitInput(on: machine, after: attaches)
        app.typeText("echo $word > \(kept)\n")
        machine.waitUntil("the shell still knows the word") { machine.read(kept) == "kept\n" }
    }

    func testAfterACutTheAppReconnectsByItself() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)

        app.openNewTerminal(on: machine)
        app.proveTyping(on: machine, as: "before")

        let made = machine.connectionsMade
        let attaches = machine.attaches

        machine.network("cut")
        machine.waitUntil("the app connected again") { machine.connectionsMade > made }
        app.awaitInput(on: machine, after: attaches)

        // The keyboard is where it was.
        app.proveTyping(on: machine, as: "after")
    }

    func testAMachineThatWasAwayIsConnectedToOnceItIsBack() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)

        app.openNewTerminal(on: machine)
        app.proveTyping(on: machine, as: "before")

        let attaches = machine.attaches

        machine.network("refuse")
        machine.network("cut")
        app.awaitCovered(within: 10)

        machine.network("pass")
        app.awaitInput(on: machine, after: attaches, within: 60)
        app.proveTyping(on: machine, as: "after")
    }

    func testWhatIsTypedIntoAFrozenNetworkIsNotSentLater() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let late = machine.newName("late")
        let covered = machine.newName("covered")

        app.openNewTerminal(on: machine)
        app.proveTyping(on: machine, as: "before")

        let attaches = machine.attaches

        // Nobody can know yet that it does not arrive: it was taken, and not refused.
        machine.network("freeze")
        app.typeText("echo late > \(late)\n")
        XCTAssertTrue(app.buttons["Escape"].isEnabled, "the app knew too soon for this test")

        // The app finds out by itself, and says so.
        app.awaitCovered(within: 45)
        app.typeText("echo covered > \(covered)\n")

        machine.network("pass")
        app.awaitInput(on: machine, after: attaches, within: 60)
        app.proveTyping(on: machine, as: "after")

        // What came before would have arrived before.
        XCTAssertNil(machine.read(late))
        XCTAssertNil(machine.read(covered))
    }

    func testLeavingTheAppLetsGoOfTheMachineAndComingBackGoesOn() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let kept = machine.newName("kept")

        app.openNewTerminal(on: machine)
        app.typeText("word=kept\n")
        app.proveTyping(on: machine, as: "before")

        XCUIDevice.shared.press(.home)
        machine.waitUntil("the app let go of the machine", within: 10) { machine.connectionsOpen == 0 }

        let made = machine.connectionsMade
        let attaches = machine.attaches

        // Long enough for a try that must not come.
        sleep(5)
        XCTAssertEqual(machine.connectionsMade, made, "the app connected while it was away")

        app.activate()
        app.awaitInput(on: machine, after: attaches)

        // The same tab, whose shell ran on.
        app.typeText("echo $word > \(kept)\n")
        machine.waitUntil("the shell still knows the word") { machine.read(kept) == "kept\n" }
    }

    func testAMachineThatRefusedTheLoginIsReachedWithTryAgain() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let keys = try machine.forgetKeys()

        forgotten = keys
        machine.network("cut")

        // It asks for no login again by itself: the person puts the key there, and says so.
        app.buttons["Not Connected"].awaited(within: 30).tap()
        app.staticTexts["This iPhone's Key"].awaited()

        try machine.take(keys: keys)
        forgotten = nil
        app.buttons["Try Again"].awaited().tap()
        app.staticTexts["Connected"].awaited(within: 30)
    }
}
