//
//  XCUIApplication+Live.swift
//  ZuttoMobileUITests
//

import XCTest

extension XCUIApplication {
    /// The app, started for real, with the test machine and no other in its list. Every test
    /// that lets the app connect starts it here and nowhere else (`check.sh`): it takes the
    /// machine first, which there is only where `test-app.sh` runs, in a Simulator of its own.
    @MainActor
    static func launched(on machine: TestMachine) throws -> XCUIApplication {
        let app = XCUIApplication()

        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        if app.buttons["Add a Machine"].waitForExistence(timeout: 5) {
            try app.addFirst(machine)
        }

        app.awaitList()

        return app
    }

    /// Waits for the list with the machine connected. The tab that was shown when the app was
    /// left, by this test or the one before, is opened again over it.
    @MainActor
    func awaitList() {
        let back = navigationBars.buttons["BackButton"]

        if back.waitForExistence(timeout: 3) {
            back.tap()
        }

        row(TestMachine.name).awaited()
        awaitConnected()
    }

    /// Adds the machine from the welcome screen, as a person does: its key goes to the
    /// machine, and the host key is compared.
    @MainActor
    func addFirst(_ machine: TestMachine) throws {
        buttons["Add a Machine"].awaited().tap()
        navigationBars["New Machine"].awaited()

        // The test's agent is found as one on a Linux machine is.
        buttons["Linux"].tap()
        write("127.0.0.1", into: textFields["Host"])
        write(machine.user, into: textFields["User"])
        write(machine.port, into: textFields["Port"], over: "22")
        write(TestMachine.name, into: textFields["Name"])

        if !machine.takesAKey {
            let copy = buttons["Copy Key"]

            bringIntoSight(copy)
            copy.tap()
            try machine.pasteCopiedKey()
        }

        buttons["Add"].firstMatch.tap()

        // Nobody has trusted the host key yet, and nothing was asked for a login.
        staticTexts["Is This Your Machine?"].awaited()
        staticTexts[machine.fingerprint].awaited()
        buttons["Trust and Log In"].tap()

        staticTexts["Connected"].awaited(within: 30)
        buttons["Done"].tap()
    }

    /// Edits the machine's address in its form, from the list, and trusts the host key that is
    /// asked about there: the one of the address before is forgotten, so also on the way back.
    @MainActor
    func edit(_ field: String, from old: String, to new: String, whichShows fingerprint: String) {
        chooseFromMenu("Edit")
        buttons["Edit \(TestMachine.name)"].awaited().tap()
        navigationBars["Edit Machine"].awaited()
        XCTAssertEqual(textFields[field].value as? String, old)
        write(new, into: textFields[field], over: old)
        buttons["Save"].tap()

        staticTexts["Is This Your Machine?"].awaited(within: 30)
        staticTexts[fingerprint].awaited()
        buttons["Trust and Log In"].tap()

        staticTexts["Connected"].awaited(within: 30)
        navigationBars[TestMachine.name].buttons["Close"].tap()
        buttons["Done"].awaited().tap()
        awaitConnected()
    }

    /// Takes the machine out of the list, from the list.
    @MainActor
    func removeMachine() {
        chooseFromMenu("Edit")
        buttons["Remove \(TestMachine.name)"].awaited().tap()
        staticTexts["Remove “\(TestMachine.name)”?"].awaited()
        buttons["Remove"].firstMatch.tap()
        buttons["Add a Machine"].awaited()
    }

    /// Waits until the list says nothing of the machine's connection, neither that it is
    /// under way nor that it failed. Looked for as one, as one may take another's place.
    @MainActor
    func awaitConnected(file: StaticString = #filePath, line: UInt = #line) {
        let said = descendants(matching: .any)
            .matching(NSPredicate(format: "label IN %@", ["Connecting…", "Reconnecting…", "Not Connected"]))
            .firstMatch

        said.awaitGone(within: 30, file: file, line: line)
    }

    /// Makes a workspace on the machine, whose first tab opens, and has its terminal take
    /// the keyboard. Nothing is typed before the test's own agent said that the session is
    /// one of its.
    @MainActor
    func openNewTerminal(on machine: TestMachine, file: StaticString = #filePath, line: UInt = #line) {
        let attaches = machine.attaches

        buttons["Add"].awaited(file: file, line: line).tap()
        enabledButton("New Workspace").awaited(file: file, line: line).tap()
        awaitInput(on: machine, after: attaches, file: file, line: line)
    }

    /// Waits until the terminal takes what is typed: the app connected to the tab's session
    /// once more than it had, and the keys of the row, which are greyed out while typing is
    /// refused, can be tapped. That nothing is said over the terminal would be no sign: for a
    /// moment nothing is said yet.
    @MainActor
    func awaitInput(
        on machine: TestMachine,
        after attaches: Int,
        within seconds: TimeInterval = 30,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        machine.waitUntil("the app connected to the tab's session", within: seconds, file: file, line: line) {
            machine.attaches > attaches
        }

        // The row is there while the terminal has the keyboard. A tap brings none while a notice
        // is still over it.
        textViews["Terminal"].awaited(file: file, line: line)

        for _ in 0..<5 where !buttons["Escape"].waitForExistence(timeout: 1) {
            textViews["Terminal"].tap()
        }

        enabledButton("Escape").awaited(within: seconds, file: file, line: line)
    }

    /// A button by its label, only while it can be tapped.
    @MainActor
    func enabledButton(_ label: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label == %@ AND isEnabled == true", label)).firstMatch
    }

    /// Gives the open tab a name, by which the list has it.
    @MainActor
    func renameOpenTab(_ name: String) {
        chooseFromMenu("Rename")

        let alert = alerts["Rename Tab"].awaited()

        alert.textFields.firstMatch.typeText(name)
        alert.buttons["Rename"].tap()
        navigationBars[name].awaited()

        // The keyboard is the terminal's again.
        enabledButton("Escape").awaited()
    }

    /// Attaches the newest photos to the message whose field is open.
    @MainActor
    func attachPictures(_ count: Int) {
        buttons["Add to Message"].awaited().tap()
        buttons["Photo Library"].awaited().tap()

        let photos = images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'"))

        photos.firstMatch.awaited(within: 30)

        for number in 0..<count {
            photos.element(boundBy: number).tap()
        }

        navigationBars["Photos"].buttons["Add"].awaited().tap()
        awaitPicturesInTheMessage(count)
    }

    /// Waits until the field for a message has so many squares of pictures.
    @MainActor
    func awaitPicturesInTheMessage(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
        let squares = descendants(matching: .any).matching(NSPredicate(format: "label == 'Picture' OR label BEGINSWITH 'Picture.'"))
        let arrival = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == \(count)"), object: squares)

        XCTAssertEqual(XCTWaiter.wait(for: [arrival], timeout: 30), .completed, "\(squares.count) pictures, not \(count)", file: file, line: line)
    }

    /// Waits until the terminal says that its machine is not there.
    @MainActor
    func awaitCovered(within seconds: TimeInterval, file: StaticString = #filePath, line: UInt = #line) {
        let said = staticTexts.matching(NSPredicate(format: "label IN %@", ["Reconnecting…", "Not Connected"])).firstMatch

        XCTAssertTrue(said.waitForExistence(timeout: seconds), "the terminal does not say that it is not connected", file: file, line: line)
    }

    /// Types a line into the shell that writes a word into a file, and waits until it is
    /// there.
    @MainActor
    func proveTyping(on machine: TestMachine, as word: String, file: StaticString = #filePath, line: UInt = #line) {
        let name = machine.newName(word)

        typeText("echo \(word) > \(name)\n")
        machine.waitUntil("what was typed arrived: \(word)", file: file, line: line) { machine.read(name) == word + "\n" }
    }

    @MainActor
    private func write(_ text: String, into field: XCUIElement, over old: String = "") {
        bringIntoSight(field)

        if old.isEmpty {
            field.tap()
        } else {
            // What is in it is at its right end, and is chosen as a word, to be typed over.
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).doubleTap()
        }

        field.typeText(text)

        // A slow Mac shows the last letters a moment after they were typed.
        _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)], timeout: 5)
        XCTAssertEqual(field.value as? String, text)
    }

    @MainActor
    private func bringIntoSight(_ element: XCUIElement) {
        for _ in 0..<5 where !(element.exists && element.isHittable) {
            swipeUp(velocity: .slow)
        }
    }
}
