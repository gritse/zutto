//
//  EndedLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The app is ended while a message with pictures is on its way over a real connection, and
/// opened again: the message is in its field, as one that may have arrived, nothing of it is
/// sent by itself, and it can be sent once more. They run with `ZuttoEngine/Tools/test-app.sh`
/// alone, and are skipped otherwise.
@MainActor
final class EndedLiveUITests: XCTestCase {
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

    func testAnAppThatEndedDuringAnUploadHasTheMessageAgain() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let tab = machine.newName("upload")
        let counted = machine.newName("counted")
        let before = machine.filesOfMessages.count

        app.openNewTerminal(on: machine)
        app.renameOpenTab(tab)

        // The path of the picture is pasted behind it, in a shell without Return.
        app.typeText("wc -c ")
        app.buttons["Write a Message"].tap()
        app.attachPictures(1)

        // 400 kbit a second: it takes a quarter of a minute.
        machine.network("slow 20 50000")
        app.enabledButton("Send").awaited(within: 30).tap()
        machine.waitUntil("a part of the picture is on the machine") { machine.filesOfMessages.contains { 0 < $0 && $0 < machine.bytesOfAPicture } }
        app.terminate()

        // The machine keeps no half of a file.
        machine.network("pass")
        machine.waitUntil("the part is gone from the machine") { machine.filesOfMessages.count == before }

        let attaches = machine.attaches

        app.launch()
        app.awaitList()
        app.row(tab).awaited().tap()

        app.staticTexts["This may not have arrived."].awaited()
        app.awaitPicturesInTheMessage(1)
        machine.waitUntil("the app connected to the tab's session") { machine.attaches > attaches }

        // It waits for the person.
        let send = app.enabledButton("Send").awaited(within: 30)

        XCTAssertEqual(machine.filesOfMessages.count, before)

        send.tap()
        app.awaitPicturesInTheMessage(0)
        app.staticTexts["Pasted. Press Return in the terminal to run it."].awaited(within: 30)
        XCTAssertEqual(machine.filesOfMessages.filter { $0 == machine.bytesOfAPicture }.count, before + 1)

        app.textViews["Terminal"].tap()
        app.enabledButton("Escape").awaited()
        app.typeText(" > \(counted)\n")
        machine.waitUntil("the shell has the path of the whole picture") {
            machine.read(counted)?.trimmingCharacters(in: .whitespaces).hasPrefix("\(machine.bytesOfAPicture) ") == true
        }
    }

    func testAnAppThatEndedWhilePastingHasTheMessageAgain() throws {
        let machine = try XCTUnwrap(machine)
        let app = try XCUIApplication.launched(on: machine)
        let tab = machine.newName("paste")
        let pasted = machine.newName("pasted")

        app.openNewTerminal(on: machine)
        app.renameOpenTab(tab)

        // A program that says that it is Claude Code, and writes down each byte it gets: each
        // picture is a paste of its own then, with a pause behind it.
        app.typeText("stty -icanon; printf '\\033]7501;state=idle:app=claude-code\\007'; cat -uv > \(pasted)\n")
        machine.waitUntil("the program runs") { machine.read(pasted) != nil }

        app.buttons["Write a Message"].tap()
        app.attachPictures(10)
        app.textViews["Message"].tap()
        app.textViews["Message"].typeText("look at these")
        app.enabledButton("Send").awaited(within: 60).tap()

        machine.waitUntil("the first picture was pasted") { machine.read(pasted)?.contains(".png") == true }
        app.terminate()

        let part = try XCTUnwrap(machine.readOnceStill(pasted))

        XCTAssertFalse(part.lowercased().contains("look at these"), "all of it was pasted before the app ended")

        let attaches = machine.attaches

        app.launch()
        app.awaitList()
        app.row(tab).awaited().tap()

        app.staticTexts["This may not have arrived."].awaited()
        XCTAssertTrue((app.textViews["Message"].value as? String)?.lowercased().contains("look at these") == true)
        app.awaitPicturesInTheMessage(10)
        machine.waitUntil("the app connected to the tab's session") { machine.attaches > attaches }

        // It waits for the person, and does not go on where it stopped.
        let send = app.enabledButton("Send").awaited(within: 30)

        XCTAssertEqual(machine.read(pasted), part)

        send.tap()
        machine.waitUntil("all of it arrived, and Return", within: 60) {
            guard let all = machine.read(pasted), all.hasPrefix(part) else {
                return false
            }

            let again = all.dropFirst(part.count)

            return again.matches(of: /image-[^ ]*?\.png/).count == 10 && again.lowercased().hasSuffix("look at these\n")
        }

        // Handed over whole, it is not there again after the next end.
        app.staticTexts["This may not have arrived."].awaitGone()
        app.awaitPicturesInTheMessage(0)

        app.terminate()
        app.launch()
        app.awaitList()
        app.row(tab).awaited().tap()
        app.navigationBars[tab].awaited()
        XCTAssertFalse(app.staticTexts["This may not have arrived."].waitForExistence(timeout: 5))
        app.awaitPicturesInTheMessage(0)
    }
}
