//
//  ChangesUITests.swift
//  ZuttoEngineDemoUITests
//

import XCTest

/// Changes a machine's workspaces and tabs from the engine's test app as a person
/// would, in the Simulator, against the `sshd` and the agent `DemoUITests` describes,
/// with the same environment: a workspace and a tab made, named, dragged into another
/// order and moved to another workspace, the closing question with a tab another
/// Zutto opens while it stands, the last tab, and a change the machine refuses, said
/// as text; and a tab dragged while another Zutto moves tabs of its workspace,
/// dropped and let go where nothing takes it, a tab dropped at the end while another
/// Zutto opens one there, and a tab dragged down into the workspace below.
/// What the machine has after each change is asked of its agent itself (`list`),
/// beside what the app shows.
///
/// It begins with no machine in the app's list, as `DemoUITests` leaves it, and ends
/// so, with nothing open on the machine.
final class ChangesUITests: XCTestCase {
    private var environment: [String: String] {
        ProcessInfo.processInfo.environment
    }

    /// The numbers of what this test asks of the agent as another Zutto, apart from
    /// those of `DemoUITests` and of every other test of a run: the agent's answers
    /// of one run are in one file, and an answer is found there by its number.
    private var asks = Int.random(in: 10...9_999) * 100_000

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testWorkspacesAndTabsAreChangedAndWhatFailsIsSaid() throws {
        guard let port = environment["ZUTTO_SSHD_PORT"],
              let user = environment["ZUTTO_SSHD_USER"],
              let keys = environment["ZUTTO_SSHD_KEYS"],
              let asked = environment["ZUTTO_SSHD_ASKED"] else {
            throw XCTSkip("no sshd and no agent were started for this test: see ZuttoEngine/Tools/test-sshd.sh and test-agent.sh")
        }

        // The files are a test server's and a test agent's own, never a person's.
        guard asked.hasSuffix("/asked"), FileManager.default.fileExists(atPath: asked),
              !keys.contains("/.ssh/"), keys.hasSuffix("/authorized_keys") else {
            XCTFail("\(asked) and \(keys) are not the files of a test's own agent and sshd")

            return
        }

        let agent = URL(filePath: asked)
        let app = XCUIApplication()

        app.launch()
        XCTAssertTrue(app.navigationBars["Machines"].waitForExistence(timeout: 30))

        try connect(app, port: port, user: user, keys: keys)

        let counts = element("machine counts", in: app)

        wait(for: "yes", in: element("takes changes", in: app))
        wait(for: "0 tabs", in: counts)
        keep("c01 the machine takes changes, nothing open there", of: app)

        // A workspace with its first tab: in the list at once, and on the machine.
        app.buttons["New Workspace"].tap()
        XCTAssertTrue(element("tab building", in: app).waitForExistence(timeout: 30))
        wait(for: "1 tab", in: counts)

        var catalog = try list(of: agent)

        XCTAssertEqual(catalog.workspaces.count, 1)
        XCTAssertEqual(catalog.workspaces.first?.number, 1)
        XCTAssertEqual(catalog.sessions.count, 1)
        keep("c02 a new workspace with its tab", of: app)

        // The workspace is named, on its page.
        element("workspace building", in: app).tap()
        XCTAssertTrue(app.navigationBars["building"].waitForExistence(timeout: 10))
        try rename(to: "Work", in: app)
        XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 10))
        wait(for: "Work", in: element("fact Name", in: app))
        keep("c03 the workspace's page, named", of: app)

        // A second tab, made there, and named on its own page.
        app.buttons["New Tab"].tap()
        waitUntil("the workspace has two tabs", timeout: 30, in: app) { rows("tab building", in: app).count == 2 }
        tap(rows("tab building", in: app)[1], in: app)
        XCTAssertTrue(element("fact Label", in: app).waitForExistence(timeout: 10))
        try rename(to: "tests", in: app)
        XCTAssertTrue(app.navigationBars["tests"].waitForExistence(timeout: 10))
        wait(for: "tests", in: element("fact Name", in: app))
        wait(for: "Work", in: element("fact Workspace", in: app))
        wait(for: "yes", in: element("fact Takes Changes", in: app))
        keep("c04 the second tab's page, named", of: app)
        goBack(in: app)

        let building = element("tab building", in: app)
        let tests = element("tab tests", in: app)

        XCTAssertTrue(tests.waitForExistence(timeout: 10))
        XCTAssertLessThan(building.frame.minY, tests.frame.minY)

        catalog = try list(of: agent)

        XCTAssertEqual(catalog.workspaces.first?.name, "Work")
        XCTAssertEqual(catalog.sessions.map(\.name), [nil, "tests"])

        // The second tab is dragged above the first: the order is the machine's too.
        drag(from: middle(of: tests.frame), to: CGPoint(x: building.frame.midX, y: building.frame.minY + 4), in: app)
        waitUntil("the second tab is above the first", timeout: 20, in: app) { tests.frame.minY < building.frame.minY }
        try waitUntil("the machine has the tabs in the new order", agent: agent) { $0.sessions.map(\.name) == ["tests", nil] }
        keep("c05 the workspace's tabs, dragged into another order", of: app)
        goBack(in: app)

        // A second workspace, named Play.
        XCTAssertTrue(app.buttons["New Workspace"].waitForExistence(timeout: 10))
        app.buttons["New Workspace"].tap()
        XCTAssertTrue(element("workspace building", in: app).waitForExistence(timeout: 30))
        wait(for: "3 tabs", in: counts)

        // Each workspace is a section: the new one's header is further down the
        // page, which is moved up until a touch there is the page's.
        bringUp(element("workspace building", in: app), in: app)
        element("workspace building", in: app).tap()
        XCTAssertTrue(app.navigationBars["building"].waitForExistence(timeout: 10))
        try rename(to: "Play", in: app)
        XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 10))
        goBack(in: app)
        XCTAssertTrue(element("workspace Play", in: app).waitForExistence(timeout: 10))

        catalog = try list(of: agent)

        XCTAssertEqual(catalog.workspaces.map(\.name), ["Work", "Play"])
        XCTAssertEqual(catalog.workspaces.map(\.number), [1, 2])

        let play = try XCTUnwrap(catalog.workspaces.last?.id)

        // On the machine's page a tab is dragged into the other workspace.
        // A list makes only the rows near the screen: the second workspace's is below it.
        waitUntil("each workspace has a tab called building", timeout: 30, in: app) { rows("tab building", in: app).count == 2 }

        if let last = rows("tab building", in: app).last, last.maxY > app.windows.firstMatch.frame.height - 160 {
            scroll(by: 200, in: app)
        }

        drag(from: middle(of: element("tab tests", in: app).frame), to: middle(of: rows("tab building", in: app)[1]), in: app)
        try waitUntil("the tab is in the other workspace on the machine", agent: agent) { catalog in
            catalog.sessions.first { $0.name == "tests" }?.workspace == play
        }
        keep("c06 a tab dragged into another workspace", of: app)

        // A tab is moved back by the menu of its page.
        element("tab tests", in: app).tap()
        XCTAssertTrue(app.navigationBars["tests"].waitForExistence(timeout: 10))
        wait(for: "Play", in: element("fact Workspace", in: app))
        tapOnPage("Move to Workspace", in: app)
        XCTAssertTrue(app.buttons["Work"].waitForExistence(timeout: 10))
        app.buttons["Work"].tap()
        wait(for: "Work", in: element("fact Workspace", in: app))
        goBack(in: app)
        try waitUntil("the tab is back in its workspace on the machine", agent: agent) { catalog in
            catalog.sessions.first { $0.name == "tests" }?.workspace != play
        }

        // The question about closing Play stands while another Zutto opens a tab
        // there: that tab survives the closing, and the workspace with it.
        bringUp(element("workspace Play", in: app), in: app)
        element("workspace Play", in: app).tap()
        XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 10))
        tapOnPage("Close Workspace…", in: app)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        keep("c07 the question about closing a workspace", of: app)

        let theirs = "50000000-0000-4000-8000-0000000000C1"

        try ask(#"{"ask":"create","id":\#(next()),"session":"\#(theirs)","workspace":"\#(play)","name":"theirs"}"#, in: agent)
        try waitUntil("the other Zutto's tab is on the machine", agent: agent) { $0.sessions.contains { $0.id == theirs } }

        app.buttons["Close"].tap()
        XCTAssertTrue(element("tab theirs", in: app).waitForExistence(timeout: 20))
        try waitUntil("only the other Zutto's tab is left in the workspace", agent: agent) { catalog in
            catalog.sessions.filter { $0.workspace == play }.map(\.id) == [theirs]
        }

        XCTAssertTrue(app.navigationBars["Play"].exists)
        XCTAssertFalse(element("failed changes", in: app).exists)
        keep("c08 the tab another Zutto opened meanwhile survived", of: app)

        // The last tab takes its workspace along: the question says so.
        element("tab theirs", in: app).tap()
        XCTAssertTrue(app.navigationBars["theirs"].waitForExistence(timeout: 10))
        tapOnPage("Close Tab…", in: app)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "and the workspace Play")).firstMatch.waitForExistence(timeout: 5))
        keep("c09 the question about the last tab of a workspace", of: app)
        app.buttons["Close"].tap()
        XCTAssertTrue(element("tab gone", in: app).waitForExistence(timeout: 20))
        try waitUntil("the workspace went with its last tab", agent: agent) { $0.workspaces.map(\.name) == ["Work"] }
        goBack(in: app)
        XCTAssertTrue(element("workspace gone", in: app).waitForExistence(timeout: 10))
        goBack(in: app)
        wait(for: "2 tabs", in: counts)

        // The machine has as many workspaces as a catalog takes: one more is refused,
        // and its tab with it. One failed change, said in the machine's words.
        for number in 2...128 {
            try ask(#"{"ask":"create","id":\#(next()),"workspace":"\#(Self.filler(number))","number":\#(number + 100),"name":"filler \#(number)"}"#, in: agent)
        }

        try waitUntil("the machine has 128 workspaces", agent: agent, timeout: 60) { $0.workspaces.count == 128 }
        XCTAssertTrue(element("workspace filler 2", in: app).waitForExistence(timeout: 30))
        app.buttons["New Workspace"].tap()

        let failed = element("failed changes", in: app)

        XCTAssertTrue(failed.waitForExistence(timeout: 30))
        XCTAssertEqual(failed.label, "No workspace was made. Zutto on the machine refused it: “a catalog has at most 128 workspaces”.")
        XCTAssertEqual(rows("failed change", in: app).count, 1)
        wait(for: "new workspace, refused: a catalog has at most 128 workspaces", in: element("failed change", in: app))
        XCTAssertEqual(try list(of: agent).workspaces.count, 128)
        keep("c10 a change the machine refused, said as text", of: app)

        // What is the machine's again after the notice is put away.
        app.buttons["Put Away"].tap()
        waitUntil("the notice is gone", timeout: 10, in: app) { !failed.exists }

        for number in 2...128 {
            try ask(#"{"ask":"close","id":\#(next()),"workspace":"\#(Self.filler(number))"}"#, in: agent)
        }

        try waitUntil("the fillers are gone from the machine", agent: agent, timeout: 60) { $0.workspaces.count == 1 }

        // The workspace that is left is closed, with its two tabs, after its question.
        bringUp(element("workspace Work", in: app), in: app)
        element("workspace Work", in: app).tap()
        XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 10))
        tapOnPage("Close Workspace…", in: app)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()
        XCTAssertTrue(element("workspace gone", in: app).waitForExistence(timeout: 20))
        try waitUntil("nothing is open on the machine", agent: agent) { $0.workspaces.isEmpty && $0.sessions.isEmpty }
        goBack(in: app)
        XCTAssertTrue(app.staticTexts["No workspace there"].waitForExistence(timeout: 20))
        XCTAssertFalse(element("failed changes", in: app).exists)
        keep("c11 everything closed again", of: app)

        // Removed, the machine is gone from the list, as the test found it.
        tapOnPage("Remove…", in: app)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["No machine yet"].waitForExistence(timeout: 10))
    }

    /// A tab is dragged slowly through its workspace while another Zutto moves two
    /// other tabs of that workspace back and forth: the lists are held under the
    /// drag, the app runs on, and afterwards the list is the machine's, the tab
    /// where it was dropped. Without the hold (`ZUTTO_UI_WITHOUT_HOLD` starts the
    /// app so, to see it) the drag is lost on iOS 27.2 and the tab is not moved,
    /// which fails this test; on iOS 27.3 the app ended there when that was tried.
    @MainActor
    func testAListThatChangesUnderADragHolds() throws {
        let drag = try workspaceToDragIn()
        let app = drag.app
        let from = element("tab one", in: app).frame
        let to = element("tab four", in: app).frame

        keep("d01 before the drag", of: app)

        // The other Zutto moves the third tab before the second and back, twice a
        // second, for as long as the drag takes.
        let stops = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)
        let first = next()
        let agent = drag.agent
        let session = drag.sessions[2]
        let workspace = drag.workspace

        asks += 100

        DispatchQueue.global().async {
            var number = first

            while stops.wait(timeout: .now() + 0.5) == .timedOut {
                number += 1

                let index = number.isMultiple(of: 2) ? 1 : 2
                let line = #"{"ask":"move","id":\#(number),"session":"\#(session)","workspace":"\#(workspace)","index":\#(index)}"# + "\n"

                if let file = try? FileHandle(forWritingTo: agent) {
                    _ = try? file.seekToEnd()
                    try? file.write(contentsOf: Data(line.utf8))
                    try? file.close()
                }
            }

            done.signal()
        }

        let origin = app.coordinate(withNormalizedOffset: .zero)

        origin.withOffset(CGVector(dx: from.midX, dy: from.midY)).press(
            forDuration: 1.2,
            thenDragTo: origin.withOffset(CGVector(dx: to.midX, dy: to.maxY + 20)),
            withVelocity: XCUIGestureVelocity(35),
            thenHoldForDuration: 2.0
        )

        stops.signal()
        done.wait()
        sleep(2)

        // The app runs, and the list is the machine's, the dragged tab where it was dropped.
        XCTAssertEqual(app.state, .runningForeground, "the app ended under the drag")
        keep("d02 after the drag", of: app)

        let machines = try list(of: agent).sessions.compactMap(\.name)

        XCTAssertEqual(machines.last, "one")

        waitUntil("the list is in the machine's order", timeout: 20, in: app) {
            order(of: drag.names, in: app) == machines
        }

        XCTAssertFalse(element("failed changes", in: app).exists)

        try leave(drag)
    }

    /// A drag that ends without a drop lets the lists go too. A tab is dragged out
    /// of its list onto the navigation bar, where nothing takes it, and let go
    /// there, while another Zutto moves a tab of that workspace, once: nothing the
    /// person changed lets the lists go, so only the drag's own end does, and the
    /// list is the machine's afterwards, with the other Zutto's move.
    @MainActor
    func testADragThatIsCancelledLetsTheListsGo() throws {
        let drag = try workspaceToDragIn()
        let app = drag.app
        let agent = drag.agent
        let from = element("tab one", in: app).frame
        let bar = app.navigationBars.firstMatch.frame

        keep("e01 before the cancelled drag", of: app)

        // The other Zutto moves the third tab before the second while the tab is
        // in the air: three seconds from now, and the drag takes longer.
        let asked = ask(#"{"ask":"move","id":\#(next()),"session":"\#(drag.sessions[2])","workspace":"\#(drag.workspace)","index":1}"#, in: agent, after: 3)
        let origin = app.coordinate(withNormalizedOffset: .zero)

        origin.withOffset(CGVector(dx: from.midX, dy: from.midY)).press(
            forDuration: 1.2,
            thenDragTo: origin.withOffset(CGVector(dx: bar.midX, dy: bar.midY)),
            withVelocity: XCUIGestureVelocity(35),
            thenHoldForDuration: 3.0
        )

        asked.wait()

        // A drag near the list's upper edge may have moved the page: back up to the tabs.
        for _ in 0..<3 where !element("tab four", in: app).exists {
            scroll(by: 200, in: app)
        }

        // The machine has the other Zutto's move and none of the person's.
        let moved = ["one", "three", "two", "four"]

        try waitUntil("the other Zutto's move is made", agent: agent) { $0.sessions.compactMap(\.name) == moved }
        XCTAssertEqual(app.state, .runningForeground, "the app ended under the drag")

        // And the list shows it: the drag's end let the lists go.
        waitUntil("the list shows the other Zutto's move", timeout: 20, in: app) {
            order(of: drag.names, in: app) == moved
        }

        keep("e02 after the cancelled drag", of: app)
        XCTAssertEqual(try list(of: agent).sessions.compactMap(\.name), moved)
        XCTAssertFalse(element("failed changes", in: app).exists)

        try leave(drag)
    }

    /// A tab is let go at the end of its workspace while another Zutto opens a tab
    /// there: it lands behind the last tab the list showed, and before the one that
    /// came, which the person had not seen. That holds only because the drop is
    /// reported before the drag says that it has ended, which lets the lists go.
    @MainActor
    func testADropAtTheEndLandsBeforeWhatCameMeanwhile() throws {
        let drag = try workspaceToDragIn()
        let app = drag.app
        let agent = drag.agent
        let from = element("tab one", in: app).frame
        let to = element("tab four", in: app).frame
        let theirs = "50000000-0000-4000-8000-0000000000D5"

        // Three seconds from now the tab is in the air, and stays there for longer.
        let asked = ask(#"{"ask":"create","id":\#(next()),"session":"\#(theirs)","workspace":"\#(drag.workspace)","name":"theirs"}"#, in: agent, after: 3)

        self.drag(from: middle(of: from), to: CGPoint(x: to.midX, y: to.maxY + 20), in: app)
        asked.wait()

        let expected = ["two", "three", "four", "one", "theirs"]

        try waitUntil("the tab is behind the last one shown, on the machine", agent: agent) { tabs(of: drag.workspace, in: $0) == expected }

        waitUntil("the list shows both", timeout: 20, in: app) {
            order(of: drag.names + ["theirs"], in: app) == expected
        }

        keep("f01 a tab dropped at the end while another came there", of: app)
        XCTAssertFalse(element("failed changes", in: app).exists)

        try leave(drag)
    }

    /// A tab is dragged down into the workspace below, and lands in the gap the
    /// list shows: let go over the other workspace's header, at the end of its own,
    /// and then between two tabs of the other workspace, twice. Each time the
    /// machine has what the list shows. Each workspace is a section with its tabs
    /// alone, as the system reports a wrong place otherwise (`WorkspaceSection`).
    @MainActor
    func testATabDraggedDownIntoAnotherWorkspaceLandsWhereItIsLetGo() throws {
        let drag = try workspaceToDragIn(tabs: 3, with: ["o1", "o2", "o3"])
        let app = drag.app
        let agent = drag.agent

        // What the machine has is what the list shows, in both workspaces.
        func settled(_ what: String, _ own: [String], _ other: [String]) throws {
            try waitUntil(what + ", on the machine", agent: agent) { tabs(of: drag.workspace, in: $0) == own && tabs(of: drag.other, in: $0) == other }

            waitUntil(what + ", in the list", timeout: 20, in: app) {
                order(of: drag.names + drag.others, in: app) == own + other
            }

            XCTAssertFalse(element("failed changes", in: app).exists)
        }

        func tab(_ name: String) -> CGPoint {
            middle(of: element("tab " + name, in: app).frame)
        }

        // Over the other workspace's header the gap is at the end of its own.
        self.drag(from: tab("one"), to: middle(of: element("workspace Other", in: app).frame), in: app)
        try settled("a tab at the end of its own workspace", ["two", "three", "one"], ["o1", "o2", "o3"])
        keep("g01 let go over the other workspace's header", of: app)

        // Onto the second tab of the other workspace, whose rows have moved up by
        // the row that was lifted: the gap is behind that tab.
        self.drag(from: tab("two"), to: tab("o2"), in: app)
        try settled("a tab between the second and the third tab below", ["three", "one"], ["o1", "o2", "two", "o3"])
        keep("g02 a tab dragged down between two tabs of another workspace", of: app)

        // Onto its first tab: the gap is behind the first.
        self.drag(from: tab("three"), to: tab("o1"), in: app)
        try settled("a tab between the first and the second tab below", ["one"], ["o1", "three", "o2", "two", "o3"])

        try leave(drag)
    }

    // MARK: A workspace to drag in

    /// The app on the test's machine and what another Zutto opened there: a
    /// workspace of up to four tabs, and a second one below it when the test asked
    /// for its tabs.
    private struct Drag {
        let app: XCUIApplication
        let agent: URL
        let workspace: String
        let sessions: [String]
        let names: [String]
        let other: String
        let others: [String]
    }

    /// Starts the app, connects it to the test's machine, has another Zutto open a
    /// workspace with so many tabs there, and a second one with the tabs named,
    /// and moves the page up to them. It returns once every tab has said what its
    /// program reports, the last thing told of a new one, so that nothing moves the
    /// page under a drag. Skipped without the test's sshd and agent.
    @MainActor
    private func workspaceToDragIn(tabs: Int = 4, with others: [String] = []) throws -> Drag {
        guard let port = environment["ZUTTO_SSHD_PORT"],
              let user = environment["ZUTTO_SSHD_USER"],
              let keys = environment["ZUTTO_SSHD_KEYS"],
              let asked = environment["ZUTTO_SSHD_ASKED"] else {
            throw XCTSkip("no sshd and no agent were started for this test: see ZuttoEngine/Tools/test-sshd.sh and test-agent.sh")
        }

        guard asked.hasSuffix("/asked"), FileManager.default.fileExists(atPath: asked),
              !keys.contains("/.ssh/"), keys.hasSuffix("/authorized_keys") else {
            XCTFail("\(asked) and \(keys) are not the files of a test's own agent and sshd")

            throw NotTheTestsOwn()
        }

        let agent = URL(filePath: asked)
        let app = XCUIApplication()

        if environment["ZUTTO_UI_WITHOUT_HOLD"] != nil {
            app.launchArguments += ["-withoutHold"]
        }

        app.launch()
        XCTAssertTrue(app.navigationBars["Machines"].waitForExistence(timeout: 30))

        try connect(app, port: port, user: user, keys: keys)

        let workspace = "A0000000-0000-4000-8000-0000000000D1"
        let names = Array(["one", "two", "three", "four"].prefix(tabs))
        let sessions = (1...tabs).map { "50000000-0000-4000-8000-0000000000D\($0)" }

        try ask(#"{"ask":"create","id":\#(next()),"workspace":"\#(workspace)","number":1,"name":"Drag"}"#, in: agent)

        for (session, name) in zip(sessions, names) {
            try ask(#"{"ask":"create","id":\#(next()),"session":"\#(session)","workspace":"\#(workspace)","name":"\#(name)"}"#, in: agent)
        }

        let other = "A0000000-0000-4000-8000-0000000000E1"

        if !others.isEmpty {
            try ask(#"{"ask":"create","id":\#(next()),"workspace":"\#(other)","number":2,"name":"Other"}"#, in: agent)
        }

        for (number, name) in others.enumerated() {
            let session = "50000000-0000-4000-8000-0000000000E\(number + 1)"

            try ask(#"{"ask":"create","id":\#(next()),"session":"\#(session)","workspace":"\#(other)","name":"\#(name)"}"#, in: agent)
        }

        // A list makes only the rows near the screen: the page is moved up until
        // the workspace's header is right below the navigation bar.
        let header = element("workspace Drag", in: app)

        if !header.waitForExistence(timeout: 10) {
            scroll(by: 300, in: app)
        }

        XCTAssertTrue(header.waitForExistence(timeout: 30))

        if header.frame.minY > 160 {
            scroll(by: min(header.frame.minY - 110, 540), in: app)
        }

        for name in names + others {
            wait(for: "needs you", in: element("tab " + name, in: app))
        }

        return Drag(app: app, agent: agent, workspace: workspace, sessions: sessions, names: names, other: other, others: others)
    }

    /// The names of a workspace's tabs as the machine's agent has them, in its order.
    private func tabs(of workspace: String, in listed: Listed) -> [String] {
        listed.sessions.filter { $0.workspace == workspace }.compactMap(\.name)
    }

    /// Presses a place until the row there lifts, moves it slowly to another place,
    /// and lets go after a moment.
    /// The rest before the movement is short on purpose: a row that had rested for
    /// 3 s did not follow the finger at all in the Simulator of iOS 27.3, 10 times of
    /// 10, with nothing changed meanwhile; after 2.5 s it did.
    @MainActor
    private func drag(from: CGPoint, to: CGPoint, in app: XCUIApplication) {
        let origin = app.coordinate(withNormalizedOffset: .zero)

        origin.withOffset(CGVector(dx: from.x, dy: from.y)).press(
            forDuration: 1.5,
            thenDragTo: origin.withOffset(CGVector(dx: to.x, dy: to.y)),
            withVelocity: XCUIGestureVelocity(35),
            thenHoldForDuration: 2.0
        )
    }

    /// The tabs of these names as the page shows them, from the top down; a tab
    /// whose row the list has not made is left out.
    @MainActor
    private func order(of names: [String], in app: XCUIApplication) -> [String] {
        names
            .map { (name: $0, row: element("tab " + $0, in: app)) }
            .filter { $0.row.exists }
            .map { (name: $0.name, top: $0.row.frame.minY) }
            .sorted { $0.top < $1.top }
            .map(\.name)
    }

    /// Leaves nothing open on the machine, and takes the machine from the app's list.
    @MainActor
    private func leave(_ drag: Drag) throws {
        let app = drag.app

        for workspace in try list(of: drag.agent).workspaces {
            try ask(#"{"ask":"close","id":\#(next()),"workspace":"\#(workspace.id)"}"#, in: drag.agent)
        }

        try waitUntil("nothing is open on the machine", agent: drag.agent) { $0.workspaces.isEmpty }
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["No workspace there"].waitForExistence(timeout: 20))
        tapOnPage("Remove…", in: app)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["No machine yet"].waitForExistence(timeout: 10))
    }

    // MARK: The machine

    /// Adds the test's machine, puts the phone's key there, trusts its host key, and
    /// opens its page, connected. A machine that an earlier run left is removed first.
    @MainActor
    private func connect(_ app: XCUIApplication, port: String, user: String, keys: String) throws {
        let row = element("machine This Mac", in: app)

        if row.exists {
            row.tap()
            tapOnPage("Remove…", in: app)
            app.buttons["Remove"].tap()
            XCTAssertTrue(app.staticTexts["No machine yet"].waitForExistence(timeout: 10))
        }

        app.buttons["This Phone's Key"].tap()

        let line = app.staticTexts["key line"]

        XCTAssertTrue(line.waitForExistence(timeout: 20))
        try (line.label + "\n").write(toFile: keys, atomically: false, encoding: .utf8)
        goBack(in: app)

        app.buttons["Add"].tap()
        XCTAssertTrue(app.textFields["name"].waitForExistence(timeout: 10))
        type("This Mac", into: app.textFields["name"])
        type("127.0.0.1", into: app.textFields["host"])
        type(port, into: app.textFields["port"], replacing: "22")
        type(user, into: app.textFields["user"])
        app.buttons["Save"].tap()

        XCTAssertTrue(row.waitForExistence(timeout: 10))
        wait(for: "hostKeyUnknown", in: row)
        row.tap()
        XCTAssertTrue(app.staticTexts["fingerprint"].waitForExistence(timeout: 10))
        app.swipeUp()
        app.buttons["Trust This Key"].tap()
        app.swipeDown()

        if !app.staticTexts["Connected"].waitForExistence(timeout: 40) {
            keep("failed, the machine is not connected", of: app)
            XCTFail("the machine is not connected")
        }
    }

    /// The id of a workspace that only fills the machine's catalog.
    private static func filler(_ number: Int) -> String {
        String(format: "AF000000-0000-4000-8000-%012d", number)
    }

    // MARK: The machine's agent, asked as another Zutto

    /// What the machine has, as its agent answers `list`.
    private struct Listed: Decodable {
        struct Workspace: Decodable {
            let id: String
            let number: Int
            let name: String?
        }

        struct Session: Decodable {
            let id: String
            let workspace: String?
            let name: String?
        }

        let id: Int
        let workspaces: [Workspace]
        let sessions: [Session]
    }

    /// The agent did not answer `list` in its time.
    private struct NoAnswer: Error {}

    /// The files a test was told are not those of an agent and an sshd of its own.
    private struct NotTheTestsOwn: Error {}

    private func next() -> Int {
        asks += 1

        return asks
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

    /// Has another Zutto ask for something so many seconds from now, while a row is
    /// dragged, as a drag holds this thread. What is returned is signalled once it is
    /// asked.
    private func ask(_ request: String, in asked: URL, after seconds: TimeInterval) -> DispatchSemaphore {
        let done = DispatchSemaphore(value: 0)

        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
            if let file = try? FileHandle(forWritingTo: asked) {
                _ = try? file.seekToEnd()
                try? file.write(contentsOf: Data((request + "\n").utf8))
                try? file.close()
            }

            done.signal()
        }

        return done
    }

    /// Asks the machine's agent what it has, and reads its answer where the agent's
    /// script writes what it was answered.
    private func list(of asked: URL) throws -> Listed {
        let number = next()
        let answered = asked.deletingLastPathComponent().appending(path: "answered")
        let end = Date().addingTimeInterval(20)

        try ask(#"{"ask":"list","id":\#(number)}"#, in: asked)

        while Date() < end {
            let lines = (try? String(contentsOf: answered, encoding: .utf8)) ?? ""

            for line in lines.split(whereSeparator: \.isNewline).reversed() where line.contains("\"id\":\(number),") {
                if let listed = try? JSONDecoder().decode(Listed.self, from: Data(line.utf8)), listed.id == number {
                    return listed
                }
            }

            usleep(50000)
        }

        throw NoAnswer()
    }

    /// Waits until the machine's agent says that something holds there.
    private func waitUntil(_ what: String, agent asked: URL, timeout: TimeInterval = 30, _ holds: (Listed) -> Bool) throws {
        let end = Date().addingTimeInterval(timeout)

        while try !holds(list(of: asked)) {
            guard Date() < end else {
                XCTFail("not within \(timeout) s on the machine: \(what)")

                return
            }

            usleep(200000)
        }
    }

    // MARK: The app

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Names what the page is of, by its Rename… button and the system's alert.
    @MainActor
    private func rename(to name: String, in app: XCUIApplication) throws {
        tapOnPage("Rename…", in: app)

        // The field of the system's alert, which has no name of its own there.
        let field = app.alerts.textFields.firstMatch

        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()

        if let old = field.value as? String, old != "Name" {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }

        field.typeText(name)
        app.alerts.buttons["Rename"].tap()
    }

    /// Where the rows of a name are, from the top down. A row is found several times
    /// under its name, as the link and as what is in it, whose middles differ by less
    /// than a point or so: each place counts once, as the link, which begins higher.
    @MainActor
    private func rows(_ identifier: String, in app: XCUIApplication) -> [CGRect] {
        let found = app.descendants(matching: .any).matching(identifier: identifier).allElementsBoundByIndex
            .map(\.frame)
            .filter { !$0.isEmpty }
            .sorted { $0.minY < $1.minY }

        return found.reduce(into: []) { rows, frame in
            if !rows.contains(where: { $0.minY <= frame.midY && frame.midY <= $0.maxY }) {
                rows.append(frame)
            }
        }
    }

    /// Moves a page up by so many points, slowly enough that it does not coast on.
    @MainActor
    private func scroll(by points: CGFloat, in app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))

        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -points)), withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// Taps the middle of a row.
    @MainActor
    private func tap(_ row: CGRect, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: row.midX, dy: row.midY)).tap()
    }

    private func middle(of frame: CGRect) -> CGPoint {
        CGPoint(x: frame.midX, y: frame.midY)
    }

    /// Waits until something holds, and keeps a picture of the screen when it does not.
    @MainActor
    private func waitUntil(_ what: String, timeout: TimeInterval, in app: XCUIApplication, _ holds: () -> Bool) {
        let end = Date().addingTimeInterval(timeout)

        while !holds() {
            guard Date() < end else {
                keep("failed, " + what, of: app)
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

    /// Moves the page up until an element is well above the screen's lower edge,
    /// where a touch is the system's and not the page's.
    @MainActor
    private func bringUp(_ element: XCUIElement, in app: XCUIApplication) {
        let lowest = app.windows.firstMatch.frame.height - 160

        for _ in 0..<4 where !(element.exists && element.frame.maxY < lowest) {
            scroll(by: 200, in: app)
        }
    }

    /// Taps a button of a page, wherever on the page it is: the page is moved up
    /// until the button is well above the screen's lower edge, where a touch is the
    /// system's and not the page's.
    @MainActor
    private func tapOnPage(_ name: String, in app: XCUIApplication) {
        let button = app.buttons[name]
        let lowest = app.windows.firstMatch.frame.height - 140

        for _ in 0..<8 where !(button.exists && button.isHittable && button.frame.maxY < lowest) {
            scroll(by: 220, in: app)
        }

        button.tap()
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
