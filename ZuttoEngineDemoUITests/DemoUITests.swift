//
//  DemoUITests.swift
//  ZuttoEngineDemoUITests
//

import XCTest

/// Drives the engine's test app as a person would, in the Simulator, against an `sshd`
/// somebody started for it on the Mac (`ZuttoEngine/Tools/test-sshd.sh`), which the
/// Simulator reaches as 127.0.0.1, with Zutto's agent started for that server
/// (`ZuttoEngine/Tools/test-agent.sh`): the machine it adds is a Linux machine with a
/// Zutto of the test's own.
///
/// What it needs is said in the environment, each name with `TEST_RUNNER_` before it
/// for `xcodebuild`: `ZUTTO_SSHD_PORT`, `ZUTTO_SSHD_USER`, `ZUTTO_SSHD_FINGERPRINT`,
/// the host key's as the script printed it, and `ZUTTO_SSHD_KEYS`, the path of its
/// `authorized_keys`, into which the test writes the app's key as a person would on
/// the machine; the server's log is read beside it, for the logins it took and the
/// connections it closed. `ZUTTO_FREE_PORT` is a port nothing listens on, and
/// `ZUTTO_SSHD_ASKED` the file the agent's script reads what another Zutto asks from.
/// With `ZUTTO_SHOTS`, a folder, it keeps a picture of each screen there. Without a
/// port or without an agent it is skipped.
///
/// It begins with an app that was never run: with no machine, and with the key that
/// the first launch makes.
final class DemoUITests: XCTestCase {
    private var environment: [String: String] {
        ProcessInfo.processInfo.environment
    }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAMachineIsAddedTrustedGivenTheKeyConnectedChangedAndRemoved() throws {
        guard let port = environment["ZUTTO_SSHD_PORT"],
              let user = environment["ZUTTO_SSHD_USER"],
              let fingerprint = environment["ZUTTO_SSHD_FINGERPRINT"],
              let keys = environment["ZUTTO_SSHD_KEYS"],
              let freePort = environment["ZUTTO_FREE_PORT"],
              let asked = environment["ZUTTO_SSHD_ASKED"] else {
            throw XCTSkip("no sshd and no agent were started for this test: see ZuttoEngine/Tools/test-sshd.sh and test-agent.sh")
        }

        // The file another Zutto's requests are written into is a test agent's own.
        guard asked.hasSuffix("/asked"), FileManager.default.fileExists(atPath: asked) else {
            XCTFail("\(asked) is no file a test's agent reads requests from")

            return
        }

        // The file it writes a key into is a test server's own, never a person's.
        guard !keys.contains("/.ssh/"), keys.hasSuffix("/authorized_keys") else {
            XCTFail("\(keys) is no authorized_keys of a test's own sshd")

            return
        }

        let app = XCUIApplication()

        app.launch()

        // The list, empty, and this phone's key, which the first launch made.
        XCTAssertTrue(app.navigationBars["Machines"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["No machine yet"].exists)
        keep("01 list, empty", of: app)

        app.buttons["This Phone's Key"].tap()

        let line = app.staticTexts["key line"]

        XCTAssertTrue(line.waitForExistence(timeout: 20))

        let key = line.label

        XCTAssertTrue(key.hasPrefix("ecdsa-sha2-nistp256 AAAA"), key)
        XCTAssertTrue(key.contains(" Zutto on "), key)
        keep("02 this phone's key", of: app)
        goBack(in: app)

        // The form: nothing red while it is empty, Save greyed out, and a sentence under a host that is none.
        app.buttons["Add"].tap()
        XCTAssertTrue(app.textFields["name"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        keep("03 form, empty", of: app)

        type("This Mac", into: app.textFields["name"])
        type("not a host", into: app.textFields["host"])
        type("x", into: app.textFields["port"])
        XCTAssertTrue(app.staticTexts["This is no name or address of a machine."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["A port is a number from 1 to 65535."].exists)
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        keep("04 form, what will not do", of: app)

        type("127.0.0.1", into: app.textFields["host"], replacing: "not a host")
        type(port, into: app.textFields["port"], replacing: "22x")
        type(user, into: app.textFields["user"])
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        keep("05 form, filled", of: app)
        app.buttons["Save"].tap()

        // The machine is in the list at once, and shows its host key, which nobody trusted yet.
        let row = app.descendants(matching: .any)["machine This Mac"].firstMatch

        XCTAssertTrue(row.waitForExistence(timeout: 10))
        wait(for: "hostKeyUnknown", in: row)
        keep("06 list, host key not trusted yet", of: app)
        row.tap()

        XCTAssertTrue(app.staticTexts["fingerprint"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["fingerprint"].label, fingerprint)
        bringOnScreen(app.staticTexts["command"], in: app)
        XCTAssertEqual(app.staticTexts["command"].label, "ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub")
        keep("07 machine, host key to compare", of: app)

        // Trusted, the machine refuses the key, which nobody put there yet.
        trustTheKey(in: app)
        XCTAssertTrue(app.staticTexts["Not connected: loginRefused"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["trouble"].label, "The machine does not take this iPhone's key for this user. Add the key's line to authorized_keys there.")
        XCTAssertTrue(app.buttons["Show This Phone's Key"].exists)
        keep("08 machine, key refused", of: app)

        // With the key's line on the machine, trying again connects: Zutto there answers, and says which it is.
        try (key + "\n").write(toFile: keys, atomically: false, encoding: .utf8)
        tapOnPage("Ask the Machine Again", in: app)
        goToTop(in: app)
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.descendants(matching: .any)["agent version"].firstMatch.exists)
        keep("09 machine, connected", of: app)

        try leaveAndReturn(in: app, serverLog: URL(filePath: keys).deletingLastPathComponent().appending(path: "sshd.log"))
        try followTheList(in: app, asked: URL(filePath: asked))

        // Edited to a port nothing listens on, it says so; the host key of the place it left goes with it.
        tapOnPage("Edit…", in: app)
        XCTAssertTrue(app.textFields["port"].waitForExistence(timeout: 10))
        type(freePort, into: app.textFields["port"], replacing: port)
        app.buttons["Save"].tap()
        goToTop(in: app)
        XCTAssertTrue(app.staticTexts["Not connected: nothingListens"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["trouble"].label, "The machine answers, and nothing listens on this port.")
        XCTAssertTrue(app.buttons["Try Again"].exists)
        keep("10 machine, nothing listens", of: app)

        // Back at its port it asks about the host key again, and connects once that is trusted.
        tapOnPage("Edit…", in: app)
        XCTAssertTrue(app.textFields["port"].waitForExistence(timeout: 10))
        type(port, into: app.textFields["port"], replacing: freePort)
        app.buttons["Save"].tap()
        goToTop(in: app)
        XCTAssertTrue(app.staticTexts["Not connected: hostKeyUnknown"].waitForExistence(timeout: 30))
        trustTheKey(in: app)
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 30))

        // The app is ended and opened again: the machine, its host key and the phone's key were kept.
        app.terminate()
        app.launch()

        let kept = app.descendants(matching: .any)["machine This Mac"].firstMatch

        XCTAssertTrue(kept.waitForExistence(timeout: 30))
        wait(for: "Connected", in: kept)
        keep("11 list, after the app was ended and opened", of: app)

        app.buttons["This Phone's Key"].tap()
        XCTAssertTrue(app.staticTexts["key line"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["key line"].label, key)
        goBack(in: app)

        // Removed, it is gone from the list.
        kept.tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 30))
        bringOnScreen(app.staticTexts["fingerprint"], in: app)
        XCTAssertTrue(app.staticTexts["fingerprint"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["fingerprint"].label, fingerprint)
        keep("12 machine, with its trusted host key", of: app)
        tapOnPage("Remove…", in: app)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["No machine yet"].waitForExistence(timeout: 10))
        keep("13 list, after the machine was removed", of: app)
    }

    /// The machine's one connection, on the machine's page while it is connected:
    /// the app is left and comes back, and what the machine's own log says is
    /// compared: one login for each time the app came back and no more, and no
    /// connection of the phone left while the app is away. Zutto's agent rides the
    /// link, so it is there for as long as the app is.
    @MainActor
    private func leaveAndReturn(in app: XCUIApplication, serverLog: URL) throws {
        let phase = app.descendants(matching: .any)["connection phase"].firstMatch
        let presence = app.descendants(matching: .any)["presence"].firstMatch
        let connection = app.descendants(matching: .any)["connection number"].firstMatch

        XCTAssertTrue(phase.waitForExistence(timeout: 10))
        wait(for: "open", in: phase)
        wait(for: "there", in: presence)

        let number = connection.label

        XCTAssertEqual(logins(in: serverLog), 1)
        keep("09a connection, the agent rides it", of: app)

        // Left: within the engine's two seconds the machine has no connection of the phone's, and none is made
        // while the app is away.
        XCUIDevice.shared.press(.home)
        waitUntil("the machine has no connection of the phone's left", timeout: 5) { self.connections(in: serverLog) == 0 }
        keep("09b the app was left", of: app)
        sleep(4)
        XCTAssertEqual(logins(in: serverLog), 1)
        XCTAssertEqual(connections(in: serverLog), 0)

        // Back: the same connection, by its number, is made again, with one login, and the agent answers on it.
        app.activate()
        wait(for: "open", in: phase)
        wait(for: "there", in: presence)
        XCTAssertEqual(connection.label, number)
        XCTAssertEqual(logins(in: serverLog), 2)
        XCTAssertEqual(connections(in: serverLog), 1)
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 30))
        keep("09c back, connected again", of: app)

        // Left and back within a second: the machine took one more login, and has one connection again. What the
        // page says is looked at only after that, as it said the same before the app was left.
        XCUIDevice.shared.press(.home)
        app.activate()
        waitUntil("the machine took one more login", timeout: 15) { self.logins(in: serverLog) == 3 }
        waitUntil("the machine has one connection of the phone's", timeout: 10) { self.connections(in: serverLog) == 1 }
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 30))
        XCTAssertEqual(logins(in: serverLog), 3)
        keep("09d left and back within a second", of: app)

        // The agent's program rides the link: more than the half minute a link without a rider is kept later, it
        // is the same one, and the machine is connected.
        sleep(35)
        XCTAssertTrue(app.staticTexts["Connected"].exists)
        XCTAssertEqual(logins(in: serverLog), 3)
        XCTAssertEqual(connections(in: serverLog), 1)
        keep("09e the link stays while the agent rides it", of: app)
    }

    /// The live list, on the machine's page: what another Zutto does on the machine
    /// shows here, a workspace and a tab opened, a tab named, moved and closed, and
    /// what the program in a tab reports; a tab's page says its facts; and the first
    /// screen counts the tabs and lists those with news.
    @MainActor
    private func followTheList(in app: XCUIApplication, asked: URL) throws {
        let workspace = "A0000000-0000-4000-8000-000000000001"
        let first = "50000000-0000-4000-8000-000000000001"
        let second = "50000000-0000-4000-8000-000000000002"
        let counts = app.descendants(matching: .any)["machine counts"].firstMatch

        // Zutto there has nothing open, which is known, and is not "nothing yet".
        XCTAssertTrue(app.staticTexts["No workspace there"].waitForExistence(timeout: 10))
        wait(for: "0 tabs", in: counts)
        keep("09f the list, nothing open there", of: app)

        // A workspace and a tab are opened there. The program in the tab reports that it needs the person.
        try ask(#"{"ask":"create","id":1,"workspace":"\#(workspace)","number":1,"name":"Work"}"#, in: asked)
        try ask(#"{"ask":"create","id":2,"session":"\#(first)","workspace":"\#(workspace)","name":"build"}"#, in: asked)

        let build = app.descendants(matching: .any)["tab build"].firstMatch

        XCTAssertTrue(app.descendants(matching: .any)["workspace Work"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(build.waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["No workspace there"].exists)
        wait(for: "needs you", in: build)
        wait(for: "Claude Code", in: build)
        wait(for: "1 tab, 1 needs you", in: counts)
        keep("09g a workspace and a tab opened there, which needs the person", of: app)

        // A second tab, without a name: it is called by its terminal's title.
        try ask(#"{"ask":"create","id":3,"session":"\#(second)","workspace":"\#(workspace)"}"#, in: asked)

        let building = app.descendants(matching: .any)["tab building"].firstMatch

        XCTAssertTrue(building.waitForExistence(timeout: 20))
        wait(for: "2 tabs, 2 needs you", in: counts)
        XCTAssertLessThan(build.frame.minY, building.frame.minY)
        keep("09h a second tab, called by its title", of: app)

        // The first is named anew there.
        try ask(#"{"ask":"rename","id":4,"session":"\#(first)","name":"tests"}"#, in: asked)

        let tests = app.descendants(matching: .any)["tab tests"].firstMatch

        XCTAssertTrue(tests.waitForExistence(timeout: 20))
        XCTAssertFalse(build.exists)
        keep("09i the first tab was renamed there", of: app)

        // The second is moved before it.
        try ask(#"{"ask":"move","id":5,"session":"\#(second)","workspace":"\#(workspace)","index":0}"#, in: asked)
        waitUntil("the second tab is above the first", timeout: 20) { building.frame.minY < tests.frame.minY }
        keep("09j the second tab was moved before the first", of: app)

        // A tab's page: what the engine says of it.
        tests.tap()
        XCTAssertTrue(app.navigationBars["tests"].waitForExistence(timeout: 10))
        wait(for: "Work", in: app.descendants(matching: .any)["fact Workspace"].firstMatch)
        wait(for: "This Mac", in: app.descendants(matching: .any)["fact Machine"].firstMatch)

        // What its program says is at the end of the page.
        let running = app.descendants(matching: .any)["fact Running"].firstMatch

        bringOnScreen(running, in: app)
        wait(for: "sleep", in: running)
        wait(for: "needs you", in: app.descendants(matching: .any)["fact Signal"].firstMatch)
        wait(for: "yes", in: app.descendants(matching: .any)["fact Claude Code"].firstMatch)
        wait(for: "running", in: app.descendants(matching: .any)["fact Session"].firstMatch)
        keep("09k a tab's facts", of: app)
        goBack(in: app)

        // The second is closed there: it is gone from the list, and from the counts.
        try ask(#"{"ask":"close","id":6,"session":"\#(second)"}"#, in: asked)
        waitUntil("the second tab is gone", timeout: 20) { !building.exists }
        wait(for: "1 tab, 1 needs you", in: counts)
        keep("09l the second tab was closed there", of: app)

        // The first screen: the tabs of all machines, and those with news.
        goBack(in: app)
        wait(for: "1 tab, 1 needs you", in: app.descendants(matching: .any)["all counts"].firstMatch)
        XCTAssertTrue(app.descendants(matching: .any)["tab tests"].firstMatch.waitForExistence(timeout: 10))
        keep("09m the first screen, with the counts and the tabs with news", of: app)

        app.descendants(matching: .any)["machine This Mac"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 10))

        // The workspace is closed there, with its tab: nothing is open again.
        try ask(#"{"ask":"close","id":7,"workspace":"\#(workspace)"}"#, in: asked)
        XCTAssertTrue(app.staticTexts["No workspace there"].waitForExistence(timeout: 20))
        wait(for: "0 tabs", in: counts)
        keep("09n the workspace was closed there", of: app)
    }

    /// Has another Zutto ask the machine's agent for something: a request as a line,
    /// written where the agent's script reads them.
    private func ask(_ request: String, in asked: URL) throws {
        let file = try FileHandle(forWritingTo: asked)

        defer {
            try? file.close()
        }

        try file.seekToEnd()
        try file.write(contentsOf: Data((request + "\n").utf8))
    }

    /// How many logins the machine took so far, as its log says.
    private func logins(in log: URL) -> Int {
        count("Accepted publickey for ", in: log)
    }

    /// How many connections the machine has now: those it took, less those it says it closed. A connection that
    /// ended before its login is said otherwise, and is in neither number.
    private func connections(in log: URL) -> Int {
        logins(in: log) - count("Closing connection to ", in: log)
    }

    private func count(_ words: String, in log: URL) -> Int {
        ((try? String(contentsOf: log, encoding: .utf8)) ?? "").components(separatedBy: words).count - 1
    }

    /// Waits until something holds.
    private func waitUntil(_ what: String, timeout: TimeInterval, _ holds: () -> Bool) {
        let end = Date().addingTimeInterval(timeout)

        while !holds() {
            guard Date() < end else {
                XCTFail("not within \(timeout) s: \(what)")

                return
            }

            usleep(50000)
        }
    }

    /// Goes back to the screen before. The button has an arrow and no words.
    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Brings a row of a page on the screen, as a list makes only the rows near it:
    /// swipes up until it is there and can be touched.
    @MainActor
    private func bringOnScreen(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
    }

    /// Taps a button of a page, wherever on the page it is.
    @MainActor
    private func tapOnPage(_ name: String, in app: XCUIApplication) {
        bringOnScreen(app.buttons[name], in: app)
        app.buttons[name].tap()
    }

    /// Moves a machine's page back to its top, where it says how the app stands with
    /// the machine, from wherever a tap on the page left it.
    @MainActor
    private func goToTop(in app: XCUIApplication) {
        let standing = app.staticTexts["Standing"]

        for _ in 0..<4 where !(standing.exists && standing.isHittable) {
            app.swipeDown()
        }
    }

    /// Taps the button that trusts the host key, which is at the end of a long page.
    @MainActor
    private func trustTheKey(in app: XCUIApplication) {
        tapOnPage("Trust This Key", in: app)
        goToTop(in: app)
    }

    /// Types into a field, after taking out what it holds.
    @MainActor
    private func type(_ text: String, into field: XCUIElement, replacing old: String = "") {
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
    }

    /// Waits until an element says something.
    @MainActor
    private func wait(for words: String, in element: XCUIElement, timeout: TimeInterval = 30) {
        let says = NSPredicate(format: "label CONTAINS %@", words)

        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: says, evaluatedWith: element)], timeout: timeout), .completed, "\(element.label) does not say \(words)")
    }

    /// Keeps a picture of the screen, when a folder for pictures was said.
    @MainActor
    private func keep(_ name: String, of app: XCUIApplication) {
        guard let folder = environment["ZUTTO_SHOTS"] else {
            return
        }

        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: folder).appending(path: name + ".png"))
    }
}
