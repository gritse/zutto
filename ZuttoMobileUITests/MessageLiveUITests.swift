//
//  MessageLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The field for a message over a real connection that is cut: what may not have arrived is in
/// the field again. They run with `ZuttoEngine/Tools/test-app.sh` alone, and are skipped
/// otherwise.
@MainActor
final class MessageLiveUITests: XCTestCase {
    private var machine: TestMachine?

    override func setUp() async throws {
        continueAfterFailure = false

        let machine = try TestMachine()

        machine.network("pass")
        self.machine = machine
    }

    override func tearDown() async throws {
        machine?.network("pass")
    }

    func testMessagesThatWereCutOffComeBackOneAfterTheOther() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let first = machine.newName("first")
        let second = machine.newName("second")
        let message = app.textViews["Message"]
        let notice = app.staticTexts["This may not have arrived."]

        app.openNewTerminal(on: machine)
        app.proveTyping(on: machine, as: "before")

        let attaches = machine.attaches

        app.buttons["Write a Message"].tap()
        message.awaited().typeText("echo 1 >> \(first)")

        // Nothing gets through any more, which nobody knows yet.
        machine.network("freeze")
        app.buttons["Send"].tap()
        message.typeText("echo 2 >> \(second)")
        app.buttons["Send"].tap()
        XCTAssertFalse(app.buttons["Send"].isEnabled)

        machine.network("cut")
        notice.awaited(within: 60)
        XCTAssertEqual(message.value as? String, "echo 1 >> \(first)")
        XCTAssertNil(machine.read(first))

        // The person sends it again once the network is back, and the other one is there.
        machine.network("pass")
        machine.waitUntil("the app connected to the tab's session again") { machine.attaches > attaches }
        app.enabledButton("Send").awaited(within: 30).tap()
        machine.waitUntil("the first arrived") { machine.read(first) == "1\n" }

        notice.awaited()
        XCTAssertEqual(message.value as? String, "echo 2 >> \(second)")
        app.enabledButton("Send").awaited().tap()
        machine.waitUntil("the second arrived") { machine.read(second) == "2\n" }

        // Neither comes back once it arrived.
        XCTAssertFalse(notice.waitForExistence(timeout: 10))
        XCTAssertEqual(machine.read(first), "1\n")
        XCTAssertEqual(machine.read(second), "2\n")
    }
}
