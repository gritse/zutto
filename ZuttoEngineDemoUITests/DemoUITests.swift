//
//  DemoUITests.swift
//  ZuttoEngineDemoUITests
//

import XCTest

/// Drives the engine's test app as a person would, in the Simulator, against an `sshd`
/// somebody started for it on the Mac (`ZuttoEngine/Tools/test-sshd.sh`), which the
/// Simulator reaches as 127.0.0.1.
///
/// What it needs is said in the environment, each name with `TEST_RUNNER_` before it
/// for `xcodebuild`: `ZUTTO_SSHD_PORT`, `ZUTTO_SSHD_USER`, `ZUTTO_SSHD_FINGERPRINT`,
/// the host key's as the script printed it, and `ZUTTO_SSHD_KEYS`, the path of its
/// `authorized_keys`, into which the test writes the app's key as a person would on
/// the machine; the server's log is read beside it, for the logins it took and the
/// connections it closed. `ZUTTO_FREE_PORT` is a port nothing listens on. With
/// `ZUTTO_SHOTS`, a folder, it keeps a picture of each screen there. Without a port it
/// is skipped.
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
              let freePort = environment["ZUTTO_FREE_PORT"] else {
            throw XCTSkip("no sshd was started for this test: see ZuttoEngine/Tools/test-sshd.sh")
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
        XCTAssertEqual(app.staticTexts["command"].label, "ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub")
        keep("07 machine, host key to compare", of: app)

        // Trusted, the machine refuses the key, which nobody put there yet.
        trustTheKey(in: app)
        XCTAssertTrue(app.staticTexts["Not connected: loginRefused"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["trouble"].label, "The machine does not take this iPhone's key for this user. Add the key's line to authorized_keys there.")
        XCTAssertTrue(app.buttons["Show This Phone's Key"].exists)
        keep("08 machine, key refused", of: app)

        // With the key's line on the machine, trying again connects.
        try (key + "\n").write(toFile: keys, atomically: false, encoding: .utf8)
        app.buttons["Ask the Machine Again"].tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 30))
        keep("09 machine, connected", of: app)

        try leaveAndReturn(in: app, serverLog: URL(filePath: keys).deletingLastPathComponent().appending(path: "sshd.log"))

        // Edited to a port nothing listens on, it says so; the host key of the place it left goes with it.
        app.buttons["Edit…"].tap()
        XCTAssertTrue(app.textFields["port"].waitForExistence(timeout: 10))
        type(freePort, into: app.textFields["port"], replacing: port)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Not connected: nothingListens"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["trouble"].label, "The machine answers, and nothing listens on this port.")
        XCTAssertTrue(app.buttons["Try Again"].exists)
        keep("10 machine, nothing listens", of: app)

        // Back at its port it asks about the host key again, and connects once that is trusted.
        app.buttons["Edit…"].tap()
        XCTAssertTrue(app.textFields["port"].waitForExistence(timeout: 10))
        type(port, into: app.textFields["port"], replacing: freePort)
        app.buttons["Save"].tap()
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
        XCTAssertTrue(app.staticTexts["fingerprint"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["fingerprint"].label, fingerprint)
        keep("12 machine, with its trusted host key", of: app)
        app.buttons["Remove…"].tap()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["No machine yet"].waitForExistence(timeout: 10))
        keep("13 list, after the machine was removed", of: app)
    }

    /// The machine's one connection, on the machine's page while it is connected: a
    /// program is run on it, the app is left and comes back, and what the machine's
    /// own log says is compared: one login for each time the app came back and no
    /// more, and no connection of the phone left while the app is away.
    @MainActor
    private func leaveAndReturn(in app: XCUIApplication, serverLog: URL) throws {
        let phase = app.descendants(matching: .any)["connection phase"].firstMatch
        let presence = app.descendants(matching: .any)["presence"].firstMatch
        let connection = app.descendants(matching: .any)["connection number"].firstMatch
        let outcome = app.staticTexts["command outcome"]
        let ran = ": cat sent the line back and ended: status 0"

        // The link is there, and a harmless command runs on it, as a machine's agent will be run.
        XCTAssertTrue(phase.waitForExistence(timeout: 10))
        wait(for: "open", in: phase)
        wait(for: "there", in: presence)

        let number = connection.label

        XCTAssertEqual(logins(in: serverLog), 1)
        app.buttons["Run a Harmless Command"].tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 10))
        wait(for: "Run 1" + ran, in: outcome)
        XCTAssertEqual(logins(in: serverLog), 1)
        keep("09a connection, a command ran on it", of: app)

        // Left: within the engine's two seconds the machine has no connection of the phone's, and none is made
        // while the app is away.
        XCUIDevice.shared.press(.home)
        waitUntil("the machine has no connection of the phone's left", timeout: 5) { self.connections(in: serverLog) == 0 }
        keep("09b the app was left", of: app)
        sleep(4)
        XCTAssertEqual(logins(in: serverLog), 1)
        XCTAssertEqual(connections(in: serverLog), 0)

        // Back: the same connection, by its number, is made again, with one login.
        app.activate()
        wait(for: "open", in: phase)
        XCTAssertTrue(app.staticTexts["Connected"].exists)
        wait(for: "there", in: presence)
        XCTAssertEqual(connection.label, number)
        XCTAssertEqual(logins(in: serverLog), 2)
        XCTAssertEqual(connections(in: serverLog), 1)
        keep("09c back, connected again", of: app)

        app.buttons["Run a Harmless Command"].tap()
        wait(for: "Run 2" + ran, in: outcome)
        XCTAssertEqual(logins(in: serverLog), 2)

        // Left and back within a second: the machine took one more login, and has one connection again. What the
        // page says is looked at only after that, as it said the same before the app was left.
        XCUIDevice.shared.press(.home)
        app.activate()
        waitUntil("the machine took one more login", timeout: 15) { self.logins(in: serverLog) == 3 }
        waitUntil("the machine has one connection of the phone's", timeout: 10) { self.connections(in: serverLog) == 1 }
        wait(for: "open", in: phase)
        XCTAssertEqual(logins(in: serverLog), 3)
        keep("09d left and back within a second", of: app)

        // Nothing rides the connection, so the engine lets it go after half a minute. The machine stays connected,
        // and whoever asks next has the link made again.
        wait(for: "resting", in: phase, timeout: 45)
        XCTAssertTrue(app.staticTexts["Connected"].exists)
        waitUntil("the machine has no connection of the phone's left", timeout: 5) { self.connections(in: serverLog) == 0 }
        keep("09e the link was let go after half a minute", of: app)

        app.buttons["Run a Harmless Command"].tap()
        wait(for: "Run 3" + ran, in: outcome)
        wait(for: "open", in: phase)
        XCTAssertEqual(logins(in: serverLog), 4)
        keep("09f the link was made again for the command", of: app)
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

    /// Taps the button that trusts the host key, which is at the end of a long page.
    @MainActor
    private func trustTheKey(in app: XCUIApplication) {
        app.swipeUp()
        app.buttons["Trust This Key"].tap()
        app.swipeDown()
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
