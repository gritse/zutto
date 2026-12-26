//
//  TerminalUITests.swift
//  ZuttoEngineDemoUITests
//

import XCTest

/// Drives a tab's terminal in the engine's test app as a person would, in the
/// Simulator, against what `ZuttoEngine/Tools/test-terminal.sh` starts for it on the
/// Mac: an `sshd`, Zutto's agent with a shell for its sessions, a note of every
/// connection the phone makes to a session, and another window that takes a session
/// when asked. It opens a tab, types, sends a message, turns the phone, leaves the
/// app and comes back, and walks through everything that lets a tab go.
///
/// What it needs is said in the environment, as that script prints it: what
/// `DemoUITests` needs, and `ZUTTO_UI_FOLDER`, a folder on the Mac that the session's
/// shell writes into and the test reads: what was typed arrives there, and so does
/// the session's size as the shell has it. `attaches` in it has a line for each
/// connection the phone made to a session, `connections` says how many the machine's
/// sshd has now, and a file `take` that the test makes there has another window take
/// the session for a while. Without them it is skipped.
///
/// It begins with an app that has no machine.
final class TerminalUITests: XCTestCase {
    private var environment: [String: String] {
        ProcessInfo.processInfo.environment
    }

    private var folder: URL {
        URL(filePath: environment["ZUTTO_UI_FOLDER"] ?? "/nowhere")
    }

    override func setUp() {
        continueAfterFailure = false
    }

    /// A run that failed while the phone was turned leaves it so.
    @MainActor
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testATabsTerminalIsOpenedTypedIntoTurnedLeftAndLetGo() throws {
        guard let port = environment["ZUTTO_SSHD_PORT"],
              let user = environment["ZUTTO_SSHD_USER"],
              let keys = environment["ZUTTO_SSHD_KEYS"],
              let asked = environment["ZUTTO_SSHD_ASKED"],
              environment["ZUTTO_UI_FOLDER"] != nil else {
            throw XCTSkip("no sshd, no agent and no folder were started for this test: see ZuttoEngine/Tools/test-terminal.sh")
        }

        guard asked.hasSuffix("/asked"), FileManager.default.fileExists(atPath: asked), !keys.contains("/.ssh/"), keys.hasSuffix("/authorized_keys") else {
            XCTFail("\(asked) and \(keys) are not a test's own")

            return
        }

        let app = XCUIApplication()

        XCUIDevice.shared.orientation = .portrait
        app.launch()
        try connect(app, port: port, user: user, keys: keys)

        // Another Zutto opens a workspace with two tabs there.
        let workspace = UUID().uuidString
        let first = UUID().uuidString
        let second = UUID().uuidString

        try ask(#"{"ask":"create","id":1,"workspace":"\#(workspace)","number":1,"name":"Work"}"#, in: asked)
        try ask(#"{"ask":"create","id":2,"session":"\#(first)","workspace":"\#(workspace)","name":"one"}"#, in: asked)
        try ask(#"{"ask":"create","id":3,"session":"\#(second)","workspace":"\#(workspace)","name":"two"}"#, in: asked)

        let one = app.descendants(matching: .any)["tab one"].firstMatch

        XCTAssertTrue(one.waitForExistence(timeout: 30))
        bringOnScreen(one, in: app)
        one.tap()

        // The surface is pushed: its tab attaches, once.
        tapOnPage("Terminal", in: app)
        waitForState("cover: none", in: app)
        XCTAssertEqual(attaches, 1)
        XCTAssertTrue(state(in: app).contains("picture: yes"))
        keep("t01 opened", of: app)

        // A message: one paste and Return. A cursor that stands still first, so that the test's taps do not wait for it.
        send(#"printf '\033[2 q'; export PS1='> '; clear"#, in: app)
        send("echo sent > \(file("sent"))", in: app)
        waitUntil("the message arrived", timeout: 20) { read("sent") == "sent\n" }

        // The session has the size of the surface, which the engine says.
        try checkSize("portrait", in: app)
        keep("t02 a message, and the size", of: app)

        // Keys of the row: text, Return, and Control-C under a program that waits.
        try "trap 'echo int > \"$1\"; exit' INT\nsleep 300 &\nwait $!\n".write(to: folder.appending(path: "waits.sh"), atomically: true, encoding: .utf8)
        send("sh \(file("waits.sh")) \(file("int"))", in: app)
        app.descendants(matching: .any)["key ^C"].firstMatch.tap()
        waitUntil("Control-C arrived", timeout: 20) { read("int") == "int\n" }

        send("cat > \(file("keys"))", in: app)
        app.descendants(matching: .any)["key /"].firstMatch.tap()
        app.descendants(matching: .any)["key return"].firstMatch.tap()
        app.descendants(matching: .any)["key ctrl"].firstMatch.tap()
        app.descendants(matching: .any)["key /"].firstMatch.tap()
        app.descendants(matching: .any)["key ^C"].firstMatch.tap()
        waitUntil("the keys arrived", timeout: 20) { read("keys")?.hasPrefix("/\n") == true }
        XCTAssertTrue(input(in: app).contains("refused: 0"))

        // The system's keyboard, typed into the terminal itself.
        keyboard(true, in: app)
        app.typeText("echo typed > \(file("typed"))\n")
        waitUntil("what was typed arrived", timeout: 30) { read("typed") == "typed\n" }
        try checkSize("portrait with the keyboard", in: app)
        keep("t03 typed with the keyboard up", of: app)

        // A prompt for a password, which shows nothing of what is typed: it is in no
        // value or name of the terminal's element either, where whoever reads the
        // screen out, and a test, would have it in clear.
        keyboard(true, in: app)
        app.typeText("read -s secret; echo read > \(file("read"))\n")
        sleep(1)
        app.typeText("hunter2")
        sleep(1)

        let element = app.descendants(matching: .any)["terminal"].firstMatch

        XCTAssertFalse(String(describing: element.value ?? "").contains("hunter2"), "the terminal's value says what was typed")
        XCTAssertFalse(element.label.contains("hunter2"), "the terminal's name says what was typed")
        XCTAssertNil(read("read"))
        app.typeText("\n")
        waitUntil("the password was read", timeout: 20) { read("read") == "read\n" }

        keyboard(false, in: app)

        // A program that has the whole screen.
        send("top -s 1 -n 8", in: app)
        sleep(3)
        keep("t04 a program with the whole screen", of: app)
        XCTAssertFalse(screenStandsStill(), "the program's screen does not move")
        keyboard(true, in: app)
        app.typeText("q")
        keyboard(false, in: app)

        // A program that draws only when its size changes, as Claude Code does outside
        // its full-screen mode: on the shell's own screen, every row with its number
        // and filled to the last column, the cursor left near the top. A movement that
        // ends where it began, with no other size told on the way, must leave the
        // terminal as the program drew it, as nothing draws it again: a terminal that
        // was resized on the way has rewrapped those rows and moved them about. A
        // movement that changed the size and came back shows the same picture after
        // two more draws.
        try """
            draw() {
                set -- $(stty size)
                fill=$(printf '%*s' "$2" '' | tr ' ' '=')
                printf '\\033[?25l\\033[2J'
                row=1
                while [ "$row" -le "$1" ]; do
                    printf '\\033[%d;1H%.*s' "$row" "$2" "row $row of $1 in $2 $fill"
                    row=$((row + 1))
                done
                printf '\\033[2;1H'
                echo "$1 $2" >> "$draws"
            }
            draws=$1
            trap draw WINCH
            draw
            while [ ! -e "$draws.stop" ]; do
                sleep 1 &
                wait $!
            done
            printf '\\033[?25h\\033[2J\\033[H'

            """.write(to: folder.appending(path: "rows.sh"), atomically: true, encoding: .utf8)
        send("sh \(file("rows.sh")) \(file("draws"))", in: app)
        keyboard(false, in: app)
        waitUntil("the program drew its rows", timeout: 20) { lines("draws") >= 1 }
        sleep(3)

        // How often it drew so far depends on when the message's keyboard went.
        var draws = lines("draws") + 1

        keyboard(true, in: app)
        waitUntil("the program drew its rows under the keyboard", timeout: 20) { lines("draws") >= draws }
        sleep(2)
        XCTAssertEqual(lines("draws"), draws, "more than one size as the keyboard came")
        XCTAssertEqual(read("draws")?.split(whereSeparator: \.isNewline).last.map(String.init), grid(in: app))

        let drawn = terminalPicture(in: app)

        keep("t04b rows drawn once, the keyboard up", of: app)

        func asDrawn(_ name: String, after more: Int = 0) {
            draws += more
            waitUntil("the program drew \(more) times more (\(name)), and drew \(lines("draws") - draws + more)", timeout: 20) { lines("draws") >= draws }
            sleep(3)
            XCTAssertEqual(lines("draws"), draws, "the program drew again: \(name)")
            keep("t04c \(name)", of: app)
            XCTAssertTrue(terminalPicture(in: app) == drawn, "the terminal does not show what the program drew: \(name)")
        }

        // Turned and back with the keyboard up, where the surface holds no row in
        // between: no size is told, and nothing was resized on the way.
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        XCUIDevice.shared.orientation = .portrait
        asDrawn("turned and back with the keyboard up")

        // The keyboard down and up: two sizes, and the same picture again.
        keyboard(false, in: app)
        keyboard(true, in: app)
        asDrawn("the keyboard down and up", after: 2)

        // A sheet with a field over it, and back.
        app.buttons["Sheet"].tap()
        XCTAssertTrue(app.textFields["field over the terminal"].waitForExistence(timeout: 10))
        app.textFields["field over the terminal"].tap()
        app.textFields["field over the terminal"].typeText("x")
        app.buttons["Done"].tap()
        waitUntil("the terminal has the keyboard again", timeout: 20) { input(in: app).contains("keyboard: yes") }
        sleep(2)
        draws = lines("draws")
        asDrawn("a sheet with a field, and back")

        // The same tab in a second surface, and back in the first: the keyboard
        // goes with each screen and comes to the next a moment later, and the size
        // without it in between is told nobody.
        app.buttons["Again"].tap()
        XCTAssertTrue(app.navigationBars["one again"].waitForExistence(timeout: 10))
        sleep(2)
        goBack(in: app)
        XCTAssertTrue(app.navigationBars["one"].waitForExistence(timeout: 10))
        waitUntil("the terminal has the keyboard again", timeout: 20) { input(in: app).contains("keyboard: yes") }
        asDrawn("a second surface, and back")

        // Turned and back without the keyboard: two sizes, and the rows of each.
        draws = lines("draws") + 1
        keyboard(false, in: app)
        waitUntil("the program drew without the keyboard", timeout: 20) { lines("draws") >= draws }
        sleep(2)

        let withoutTheKeyboard = terminalPicture(in: app)

        XCUIDevice.shared.orientation = .landscapeLeft
        draws += 1
        waitUntil("the program drew in landscape", timeout: 20) { lines("draws") >= draws }
        sleep(2)
        XCTAssertEqual(read("draws")?.split(whereSeparator: \.isNewline).last.map(String.init), grid(in: app))
        XCUIDevice.shared.orientation = .portrait
        draws += 1
        waitUntil("the program drew in portrait again", timeout: 20) { lines("draws") >= draws }
        sleep(3)
        XCTAssertEqual(lines("draws"), draws, "more than one size for a turn")
        XCTAssertTrue(terminalPicture(in: app) == withoutTheKeyboard, "the terminal does not show what the program drew after a turn and back")

        // Control Centre over it, and back: nothing is laid out, and nothing is drawn again.
        underControlCentre(in: app) {}
        sleep(2)
        XCTAssertEqual(lines("draws"), draws, "the program drew again under Control Centre")
        XCTAssertTrue(terminalPicture(in: app) == withoutTheKeyboard, "the terminal does not show what the program drew after Control Centre")

        try "".write(to: folder.appending(path: "draws.stop"), atomically: true, encoding: .utf8)
        sleep(3)

        // A clock that prints every second, and notes every change of its size as its shell has it then.
        try """
            trap 'stty size >> "$1"' WINCH
            trap 'exit 130' INT
            while [ ! -e "$1.stop" ]; do
                echo "tick $SECONDS"
                echo "$SECONDS" >> "$2"
                sleep 1 &
                wait $!
            done

            """.write(to: folder.appending(path: "clock.sh"), atomically: true, encoding: .utf8)
        send("sh \(file("clock.sh")) \(file("winch")) \(file("ticks"))", in: app)
        keyboard(false, in: app)
        waitUntil("the clock ticks", timeout: 20) { lines("ticks") >= 2 }
        sleep(2)

        // The keyboard comes and goes, and the phone is turned: one change of size
        // each time, when the movement ends, to the size the engine says.
        var changes = lines("winch")

        func movedOnce(_ name: String) {
            changes += 1
            waitUntil("the clock saw one change of size (\(name)), and saw \(lines("winch") - changes + 1)", timeout: 20) { lines("winch") >= changes }
            sleep(2)
            XCTAssertEqual(lines("winch"), changes, "more than one change of size: \(name)")
            XCTAssertEqual(read("winch")?.split(whereSeparator: \.isNewline).last.map(String.init), grid(in: app), name)
        }

        keyboard(true, in: app)
        movedOnce("the keyboard came")
        keep("t05 the keyboard up under a clock", of: app)
        keyboard(false, in: app)
        movedOnce("the keyboard went")

        XCUIDevice.shared.orientation = .landscapeLeft
        movedOnce("turned to landscape")
        keep("t06 landscape", of: app)
        XCTAssertFalse(screenStandsStill(), "the clock stands still in landscape")

        XCUIDevice.shared.orientation = .portrait
        movedOnce("turned back")

        // Turned with the keyboard up, where the surface may hold less than one row:
        // one change of size at most, to the size the engine says, and none to a
        // size the surface does not hold.
        func movedAtMostOnce(_ name: String) {
            sleep(4)

            let now = lines("winch")

            XCTAssertLessThanOrEqual(now, changes + 1, "more than one change of size: \(name)")

            if now > changes {
                XCTAssertEqual(read("winch")?.split(whereSeparator: \.isNewline).last.map(String.init), grid(in: app), name)
            }

            changes = now
        }

        keyboard(true, in: app)
        movedOnce("the keyboard came again")
        XCUIDevice.shared.orientation = .landscapeLeft
        movedAtMostOnce("turned to landscape with the keyboard up")
        keep("t06b landscape with the keyboard up", of: app)
        XCUIDevice.shared.orientation = .portrait
        movedAtMostOnce("turned back with the keyboard up")
        keyboard(false, in: app)
        movedOnce("the keyboard went again")

        // A sheet and a full-screen cover over it: it stays attached.
        for over in ["Sheet", "Cover"] {
            app.buttons[over].tap()
            XCTAssertTrue(app.textFields["field over the terminal"].waitForExistence(timeout: 10))
            app.textFields["field over the terminal"].tap()
            app.textFields["field over the terminal"].typeText("x")
            keep("t07 under a \(over.lowercased())", of: app)
            app.buttons["Done"].tap()
            waitForState("cover: none", in: app)
            XCTAssertEqual(attaches, 1, over)
        }

        // The keyboard of a field over the terminal moved the page under it, which
        // the clock saw. From here on nothing changes the surface's size.
        sleep(2)

        var changesOfSize = lines("winch")

        // The same tab in a second surface, pushed over the first: the one in sight has the terminal, and nothing is attached twice.
        app.buttons["Again"].tap()
        sleep(2)
        waitForState("cover: none", in: app)
        XCTAssertEqual(attaches, 1)
        XCTAssertFalse(screenStandsStill(), "the second surface's terminal does not move")
        keep("t08 a second surface for the same tab", of: app)

        // A swipe back that is not finished lets nothing go, and attaches nothing
        // below: dragged slowly a quarter of the way and held there, so that it is
        // let go without speed and goes back. The second page is still on top.
        XCTAssertTrue(app.navigationBars["one again"].exists)

        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))

        edge.press(
            forDuration: 0.2,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)),
            withVelocity: .slow,
            thenHoldForDuration: 1
        )
        sleep(2)
        XCTAssertTrue(app.navigationBars["one again"].exists, "the swipe back was finished")
        waitForState("cover: none", in: app)
        XCTAssertEqual(attaches, 1)

        // Popped, the first surface is in sight again and has the terminal.
        goBack(in: app)
        sleep(2)
        XCTAssertTrue(app.navigationBars["one"].exists)
        waitForState("cover: none", in: app)
        XCTAssertEqual(attaches, 1)
        XCTAssertFalse(screenStandsStill(), "the first surface's terminal does not move after the second was popped")
        keep("t09 back in the first surface", of: app)

        // The same surface is handed the other tab: the old one is let go, the new
        // one attached, and the keyboard stays with the surface.
        keyboard(true, in: app)
        app.buttons["Other"].tap()
        waitUntil("the other tab attached", timeout: 30) { attaches == 2 }
        waitForState("cover: none", in: app)
        XCTAssertTrue(app.navigationBars["two"].waitForExistence(timeout: 10))
        waitUntil("the other tab's terminal has the keyboard", timeout: 10) { input(in: app).contains("keyboard: yes") }
        app.typeText("echo two > \(file("two"))\n")
        waitUntil("what was typed arrived in the other tab", timeout: 30) { read("two") == "two\n" }
        keep("t10 the other tab in the same surface", of: app)
        app.buttons["Other"].tap()
        waitUntil("the first tab attached again", timeout: 30) { attaches == 3 }
        waitForState("cover: none", in: app)
        waitUntil("the first tab's terminal has the keyboard again", timeout: 10) { input(in: app).contains("keyboard: yes") }
        keyboard(false, in: app)
        XCTAssertFalse(screenStandsStill(), "the first tab's terminal does not move after it came back")
        sleep(2)
        changesOfSize = lines("winch")

        // Popped: let go. Pushed again: attached again, and the program saw no other size meanwhile.
        goBack(in: app)
        XCTAssertTrue(app.buttons["Terminal"].waitForExistence(timeout: 10))
        sleep(2)
        XCTAssertEqual(attaches, 3)
        app.buttons["Terminal"].tap()
        waitUntil("the tab attached again", timeout: 30) { attaches == 4 }
        waitForState("cover: none", in: app)
        XCTAssertEqual(lines("winch"), changesOfSize, "the session was resized on the way out or back")
        keep("t11 pushed again", of: app)

        // The app is left: the session is told close, and no connection of the phone stays on the machine.
        let ticks = lines("ticks")

        XCUIDevice.shared.press(.home)
        waitUntil("no connection is left on the machine, which has \(connections)", timeout: 20) { connections == 0 }
        sleep(8)
        XCTAssertGreaterThan(lines("ticks"), ticks + 5, "the session did not run on while the app was away")

        // Back: a fresh view, painted with what came meanwhile, and it moves.
        app.activate()
        waitForState("cover: none", in: app, timeout: 60)
        XCTAssertEqual(attaches, 5)
        XCTAssertFalse(screenStandsStill(), "the terminal stands still after the return")
        XCTAssertEqual(lines("winch"), changesOfSize, "the session was resized by leaving or returning")
        keep("t12 after leaving and returning", of: app)
        XCTAssertTrue(input(in: app).contains("takes input: yes"))

        // Left and come back to under a sheet whose field has the keyboard: the
        // fresh view takes the old one's place under the sheet, and the terminal has
        // the keyboard again once the sheet is gone, as it had it before.
        keyboard(true, in: app)
        app.buttons["Sheet"].tap()
        XCTAssertTrue(app.textFields["field over the terminal"].waitForExistence(timeout: 10))
        app.textFields["field over the terminal"].tap()
        app.textFields["field over the terminal"].typeText("x")

        let underTheSheet = attaches

        XCUIDevice.shared.press(.home)
        waitUntil("no connection is left on the machine, which has \(connections)", timeout: 20) { connections == 0 }
        app.activate()
        waitUntil("the tab attached again under the sheet", timeout: 60) { attaches == underTheSheet + 1 }
        sleep(3)
        keep("t12b attached again under a sheet", of: app)
        app.buttons["Done"].tap()
        waitForState("cover: none", in: app, timeout: 30)
        waitUntil("the terminal has the keyboard again after the sheet: \(input(in: app))", timeout: 10) { input(in: app).contains("keyboard: yes") }
        keep("t12c the keyboard is the terminal's again", of: app)
        keyboard(false, in: app)
        sleep(2)

        // Left and come back to within a second, three times.
        for _ in 1...3 {
            XCUIDevice.shared.press(.home)
            app.activate()
        }

        waitForState("cover: none", in: app, timeout: 60)
        XCTAssertFalse(screenStandsStill(), "the terminal stands still after quick returns")
        XCTAssertTrue(input(in: app).contains("takes input: yes"))

        // Control Centre, pulled down from the screen's corner: the app is in front
        // and not active, which is not away. Nothing is let go and nothing reconnects.
        waitForState("cover: none", in: app, timeout: 60)
        sleep(2)

        let before = attaches

        underControlCentre(in: app) {
            sleep(2)
            XCTAssertTrue(state(in: app).contains("cover: none"))
            XCTAssertEqual(attaches, before)
            keep("t12d under Control Centre", of: app)
        }

        XCTAssertTrue(state(in: app).contains("cover: none"))
        XCTAssertEqual(attaches, before)
        XCTAssertTrue(input(in: app).contains("takes input: yes"))

        // Another window takes the session: the tab says so, and takes it back only when asked.
        try first.write(to: folder.appending(path: "take"), atomically: true, encoding: .utf8)
        waitForState("cover: shown in another Zutto", in: app, timeout: 30)
        keep("t13 shown in another Zutto", of: app)

        let taken = attaches

        sleep(3)
        XCTAssertEqual(attaches, taken, "the tab attached again by itself while another window shows it")
        app.buttons["Show It Here"].tap()
        waitForState("cover: none", in: app, timeout: 30)
        XCTAssertEqual(attaches, taken + 1)
        XCTAssertFalse(screenStandsStill(), "the terminal stands still after it was taken back")
        keep("t14 taken back", of: app)

        // The clock is stopped and the shell left: the tab is gone, and the page with
        // it. The clock ends by its file, should its shell not end at Control-C.
        app.descendants(matching: .any)["key ^C"].firstMatch.tap()
        try "".write(to: folder.appending(path: "winch.stop"), atomically: true, encoding: .utf8)
        sleep(3)
        keep("t15 the clock was stopped", of: app)
        send("exit", in: app)
        XCTAssertTrue(app.buttons["Terminal"].waitForExistence(timeout: 30) || app.staticTexts["tab gone"].waitForExistence(timeout: 30))
        keep("t16 the tab is gone", of: app)
    }

    // MARK: The machine

    /// Adds the server as a machine, trusts its key, puts the phone's key there and
    /// waits until it is connected. The machine's page is on screen then.
    @MainActor
    private func connect(_ app: XCUIApplication, port: String, user: String, keys: String) throws {
        XCTAssertTrue(app.navigationBars["Machines"].waitForExistence(timeout: 30))
        app.buttons["This Phone's Key"].tap()

        let line = app.staticTexts["key line"]

        XCTAssertTrue(line.waitForExistence(timeout: 20))

        let key = line.label

        goBack(in: app)
        try (key + "\n").write(toFile: keys, atomically: false, encoding: .utf8)

        app.buttons["Add"].tap()
        XCTAssertTrue(app.textFields["name"].waitForExistence(timeout: 10))
        type("This Mac", into: app.textFields["name"])
        type("127.0.0.1", into: app.textFields["host"])
        type(port, into: app.textFields["port"], replacing: "22")
        type(user, into: app.textFields["user"])
        app.buttons["Save"].tap()

        let row = app.descendants(matching: .any)["machine This Mac"].firstMatch

        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.staticTexts["fingerprint"].waitForExistence(timeout: 20))
        app.swipeUp()
        app.buttons["Trust This Key"].tap()
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 30))
    }

    // MARK: The terminal's page

    @MainActor
    private func state(in app: XCUIApplication) -> String {
        app.staticTexts["terminal state"].firstMatch.label
    }

    @MainActor
    private func input(in app: XCUIApplication) -> String {
        app.staticTexts["terminal input"].firstMatch.label
    }

    @MainActor
    private func waitForState(_ words: String, in app: XCUIApplication, timeout: TimeInterval = 30) {
        XCTAssertTrue(app.staticTexts["terminal state"].firstMatch.waitForExistence(timeout: timeout))
        waitUntil("the terminal says \(words), and says \(state(in: app))", timeout: timeout) { state(in: app).contains(words) }
    }

    /// Gives the terminal the keyboard, or has nobody have it: a message's field
    /// that has it loses it to the terminal first.
    @MainActor
    private func keyboard(_ wanted: Bool, in app: XCUIApplication) {
        let key = app.descendants(matching: .any)["key keyboard"].firstMatch

        if !input(in: app).contains("keyboard: yes") {
            key.tap()
            waitUntil("the terminal has the keyboard", timeout: 10) { input(in: app).contains("keyboard: yes") }
        }

        if !wanted {
            key.tap()
            waitUntil("the keyboard went", timeout: 10) { input(in: app).contains("keyboard: no") }
        }
    }

    /// The grid the engine says, as "rows columns", the way `stty size` says it.
    @MainActor
    private func grid(in app: XCUIApplication) -> String? {
        guard let said = state(in: app).components(separatedBy: "grid: ").last, said != "none" else {
            return nil
        }

        let parts = said.split(separator: "x")

        return parts.count == 2 ? "\(parts[1]) \(parts[0])" : nil
    }

    /// Sends a message through the field: one paste and Return.
    @MainActor
    private func send(_ message: String, in app: XCUIApplication) {
        let field = app.textFields["message"]

        field.tap()
        field.typeText(message)
        app.buttons["Send"].tap()
        // A message that ends the tab takes the page away with its field.
        waitUntil("the message was taken", timeout: 10) { !field.exists || (field.value as? String ?? "") != message }
    }

    /// Waits until the size stands still, asks the shell for its own, and compares
    /// it with what the engine says.
    @MainActor
    private func checkSize(_ name: String, in app: XCUIApplication) throws {
        var last = ""

        waitUntil("the grid stands still (\(name))", timeout: 20) {
            let now = grid(in: app) ?? ""

            defer {
                last = now
            }

            usleep(700_000)

            return !now.isEmpty && now == last
        }

        let file = "size " + name

        send("stty size > '\(self.file(file))'", in: app)
        waitUntil("the shell said its size (\(name))", timeout: 20) { read(file) != nil }
        waitUntil("the shell has the size the engine says (\(name)): \(read(file) ?? "") and \(grid(in: app) ?? "")", timeout: 10) {
            read(file)?.trimmingCharacters(in: .whitespacesAndNewlines) == grid(in: app)
        }
    }

    /// Pulls Control Centre down from the screen's corner, where the app is in front
    /// and not active, looks, and closes it again.
    @MainActor
    private func underControlCentre(in app: XCUIApplication, _ look: () -> Void) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.01))
            .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        waitUntil("the app is in front and not active, and says \(input(in: app))", timeout: 10) { input(in: app).contains("app: inactive") }
        look()

        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
            .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
        waitUntil("the app is active again, and says \(input(in: app))", timeout: 10) { input(in: app).contains("app: active") }
    }

    /// A picture of the terminal alone, as it is on screen now.
    @MainActor
    private func terminalPicture(in app: XCUIApplication) -> Data {
        app.descendants(matching: .any)["terminal"].firstMatch.screenshot().pngRepresentation
    }

    /// Whether two pictures of the screen a second and a half apart are the same.
    @MainActor
    private func screenStandsStill() -> Bool {
        let first = XCUIScreen.main.screenshot().pngRepresentation

        usleep(1_600_000)

        return XCUIScreen.main.screenshot().pngRepresentation == first
    }

    // MARK: What the Mac says

    private func file(_ name: String) -> String {
        folder.appending(path: name).path
    }

    private func read(_ name: String) -> String? {
        try? String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    private func lines(_ name: String) -> Int {
        (read(name) ?? "").split(whereSeparator: \.isNewline).count
    }

    /// How many connections the phone made to a session so far.
    private var attaches: Int {
        lines("attaches")
    }

    /// How many connections the machine's sshd has now, as whoever started it counts
    /// its processes: its log says no end of a connection that was cut.
    private var connections: Int {
        Int((read("connections") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? -1
    }

    private func ask(_ request: String, in asked: String) throws {
        let file = try FileHandle(forWritingTo: URL(filePath: asked))

        defer {
            try? file.close()
        }

        try file.seekToEnd()
        try file.write(contentsOf: Data((request + "\n").utf8))
    }

    private func waitUntil(_ what: @autoclosure () -> String, timeout: TimeInterval, _ holds: () -> Bool) {
        let end = Date().addingTimeInterval(timeout)

        while !holds() {
            guard Date() < end else {
                XCTFail("not within \(timeout) s: \(what())")

                return
            }

            usleep(50000)
        }
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func bringOnScreen(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
    }

    @MainActor
    private func tapOnPage(_ name: String, in app: XCUIApplication) {
        bringOnScreen(app.buttons[name], in: app)
        app.buttons[name].tap()
    }

    @MainActor
    private func type(_ text: String, into field: XCUIElement, replacing old: String = "") {
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
    }

    @MainActor
    private func keep(_ name: String, of app: XCUIApplication) {
        guard let folder = environment["ZUTTO_SHOTS"] else {
            return
        }

        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: folder).appending(path: name + ".png"))
    }
}
