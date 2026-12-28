//
//  KilledProgramLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// Claude Code is killed over a real connection. It says nothing as it goes, so the tab still
/// counts as its own, while what is pasted goes to the shell: nothing is run there that the person
/// did not run. They run with `ZuttoEngine/Tools/test-app.sh` alone, and are skipped otherwise.
@MainActor
final class KilledProgramLiveUITests: XCTestCase {
    private var machine: TestMachine?

    private static let pasted = "Pasted. Press Return in the terminal to run it."

    override func setUp() async throws {
        continueAfterFailure = false

        let machine = try TestMachine()

        machine.network("pass")
        self.machine = machine
    }

    override func tearDown() async throws {
        machine?.network("pass")
    }

    func testAMessageIsNotRunByTheShellThatIsLeft() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let process = machine.newName("process")
        let first = machine.newName("first")
        let second = machine.newName("second")
        let message = app.textViews["Message"]

        app.openNewTerminal(on: machine)

        // A program that says that it is Claude Code, and which process it is.
        app.typeText("sh -c 'echo $$ > \(process); printf \"\\033]7501;state=idle:app=claude-code\\007\"; exec cat > /dev/null'\n")
        machine.waitUntil("the program runs") { machine.read(process)?.hasSuffix("\n") == true }

        let number = try XCTUnwrap(machine.read(process).flatMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) })

        app.buttons["Write a Message"].tap()
        message.awaited()
        machine.waitUntil("the tab counts as Claude Code's") { message.value as? String == "Message Claude" }
        app.attachPictures(1)
        message.tap()
        message.typeText("; touch \(first)")

        // 400 kbit a second: it takes a quarter of a minute.
        machine.network("slow 20 50000")
        app.enabledButton("Send").awaited(within: 30).tap()
        machine.waitUntil("a part of the picture is on the machine") { machine.filesOfMessages.contains { 0 < $0 && $0 < machine.bytesOfAPicture } }

        XCTAssertEqual(kill(number, SIGKILL), 0)

        // The machine looks once a second what is in front of a tab.
        Thread.sleep(forTimeInterval: 3)
        machine.network("pass")

        app.staticTexts[Self.pasted].awaited(within: 30)
        XCTAssertNil(machine.read(first))

        // Another one, without files, to the line that is there.
        message.tap()
        message.typeText("; touch \(second)")
        app.enabledButton("Send").awaited(within: 30).tap()
        app.staticTexts[Self.pasted].awaited(within: 30)

        Thread.sleep(forTimeInterval: 2)
        XCTAssertNil(machine.read(first))
        XCTAssertNil(machine.read(second))

        // The person runs it.
        app.textViews["Terminal"].tap()
        app.enabledButton("Escape").awaited()
        app.typeText("\n")
        machine.waitUntil("the shell ran the line") { machine.read(first) != nil && machine.read(second) != nil }
    }
}
