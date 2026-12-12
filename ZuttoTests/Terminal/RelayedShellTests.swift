//
//  RelayedShellTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The shell on the side with the window, between a real terminal view and a session
/// side that only records what it is told. No shell is started.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@MainActor
struct RelayedShellTests {
    private static let config = Config(values: ["background": ["#102030"], "foreground": ["#a0b0c0"]])

    private let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    private let session = FakeRelaySession()
    private let shell: RelayedShell

    init() {
        shell = RelayedShell(terminal: terminal, session: session)
        terminal.config = Self.config
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// The first line the view shows.
    private var firstLine: String? {
        terminal.terminalContentSnapshot(region: .all)?.rows.first?.text
    }

    /// A program that says it is at work, as the session side tells it.
    private static let working = [RelayProgramStatus(id: "", state: .working, app: "test")]

    // MARK: To the session

    /// The shell's pty has to have the view's size from the start, and the headless
    /// terminal the view's colors before a program can ask for them.
    @Test func sessionKnowsTheSizeAndTheColorsWhenTheShellStarts() throws {
        let colors = try #require(terminal.windowColors)

        shell.start(executable: "/bin/zsh", environment: [], name: "-zsh", directory: "/tmp")

        let resizes = session.calls.filter { if case .resize = $0 { true } else { false } }

        #expect(session.calls.last == .start(ShellStart(executable: "/bin/zsh", environment: [], name: "-zsh", directory: "/tmp")))
        #expect(resizes.last == .resize(terminal.terminalSize))
        #expect(session.calls.dropLast().last == .restyle(colors))
    }

    /// A session on another machine chooses its shell itself: the window says only
    /// what its terminal is to a program, and still its size and colors first.
    @Test func sessionThatChoosesItsShellIsToldTheTerminalAndNothingOfTheShell() throws {
        let colors = try #require(terminal.windowColors)

        shell.startOnHost(terminalEnvironment: ["TERM=xterm-256color"])

        let resizes = session.calls.filter { if case .resize = $0 { true } else { false } }

        #expect(session.calls.last == .start(ShellStart(terminalEnvironment: ["TERM=xterm-256color"])))
        #expect(resizes.last == .resize(terminal.terminalSize))
        #expect(session.calls.dropLast().last == .restyle(colors))
    }

    @Test func whatIsTypedInTheViewIsWrittenToTheSession() async {
        terminal.send(txt: "ls\r")

        await waitUntil { session.calls.contains(.write(bytes("ls\r"))) }

        #expect(session.calls.contains(.write(bytes("ls\r"))))
    }

    /// It takes the way of what is typed in the view, and so ends at the session.
    @Test func whatTheAppTypesIsWrittenToTheSession() async {
        shell.type("claude --resume 1\r")

        await waitUntil { session.calls.contains(.write(bytes("claude --resume 1\r"))) }

        #expect(session.calls.contains(.write(bytes("claude --resume 1\r"))))
    }

    @Test func sizeIsToldOnceUntilItChanges() {
        terminal.onResize()

        let told = session.calls.count

        terminal.onResize()

        #expect(session.calls.count == told)
        #expect(session.calls.filter { $0 == .resize(terminal.terminalSize) }.count == 1)

        terminal.setFrameSize(CGSize(width: 400, height: 300))
        terminal.onResize()

        #expect(session.calls.last == .resize(terminal.terminalSize))
        #expect(session.calls.count == told + 1)
    }

    /// A shell can start while its tab has no view to ask, so the session is given a
    /// size as soon as there is a view, and not only when the shell starts.
    @Test func sessionIsToldASizeBeforeAnythingElse() {
        let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let session = FakeRelaySession()
        let shell = RelayedShell(terminal: terminal, session: session)

        #expect(session.calls == [.resize(terminal.terminalSize)])
        #expect(shell.terminal === terminal)
    }

    /// The view takes its colors back each time it is styled, so the session has to be
    /// told each time, also when the colors are the ones it was told before.
    @Test func colorsAreToldEveryTimeTheViewIsStyled() throws {
        let colors = try #require(terminal.windowColors)
        let told = session.calls.count

        terminal.onRestyle()
        terminal.onRestyle()

        #expect(Array(session.calls.dropFirst(told)) == [.restyle(colors), .restyle(colors)])
    }

    @Test func whatTheAppShowsGoesThroughTheSession() {
        shell.show("message")

        #expect(session.calls.last == .show(bytes("message")))
    }

    /// The shell is ended before the window lets go of the session.
    @Test func endingTheShellEndsItAndThenLetsGoOfTheSession() {
        shell.terminate()

        #expect(session.calls.suffix(2) == [.terminate, .close])
    }

    @Test func whatTheShellIsToTheSystemComesFromTheSession() {
        #expect(!shell.isRunning)
        #expect(shell.processes == nil)

        session.isRunning = true
        session.processes = ShellProcesses(shell: 500, foreground: 612)

        #expect(shell.isRunning)
        #expect(shell.processes == ShellProcesses(shell: 500, foreground: 612))
    }

    // MARK: From the session

    @Test func outputOfTheShellIsShownAndGivenBack() async {
        var prints = 0

        shell.whenShellPrints { prints += 1 }

        session.emit(.shellPrinted(bytes("build"), read: 5))

        await waitUntil { prints == 1 }

        #expect(firstLine == "build")
        #expect(prints == 1)
        #expect(session.calls.last == .giveBack(5))
    }

    /// The shell printed, though nothing of it is left for the window.
    @Test func outputWithNothingToShowStillCountsAsPrinted() async {
        var prints = 0

        shell.whenShellPrints { prints += 1 }
        session.emit(.shellPrinted([], read: 4))

        await waitUntil { prints == 1 }

        #expect(prints == 1)
        #expect(session.calls.last == .giveBack(4))
    }

    @Test func whatTheAppShowsIsNotTheShellPrinting() async {
        var prints = 0

        shell.whenShellPrints { prints += 1 }

        session.emit(.appPrinted(bytes("note")))

        await waitUntil { firstLine == "note" }

        #expect(firstLine == "note")
        #expect(prints == 0)
    }

    /// The session reads the output first, and tells what it learned from it. The view
    /// reads the same bytes and says nothing, or the tab would be told twice.
    @Test func titleIsTheOneTheSessionTellsAndNotWhatTheViewReads() async throws {
        var titles: [String] = []

        shell.onTitle = { titles.append($0) }

        session.emit(.shellPrinted(bytes("\u{1B}]2;build\u{07}"), read: 14))

        await waitUntil { session.calls.last == .giveBack(14) }
        try await Task.sleep(for: .milliseconds(100))

        #expect(titles.isEmpty)

        session.emit(.titleChanged("build"))

        await waitUntil { !titles.isEmpty }

        #expect(titles == ["build"])
    }

    @Test func statusIsTheOneTheSessionTellsAndNotWhatTheViewReads() async throws {
        var reports: [ProgramStatus?] = []

        shell.onProgramStatus = { reports.append($0) }

        session.emit(.shellPrinted(bytes("\u{1B}]7501;state=working:app=test\u{07}"), read: 31))

        await waitUntil { session.calls.last == .giveBack(31) }
        try await Task.sleep(for: .milliseconds(100))

        #expect(reports.isEmpty)
        #expect(!shell.hasProgramStatus)

        session.emit(.programStatusChanged(Self.working))

        await waitUntil { !reports.isEmpty }

        #expect(reports == [ProgramStatus(program: "test", activity: .working)])
        #expect(shell.hasProgramStatus)
    }

    /// A task that is blocked makes the program blocked, as in a tab without the relay.
    @Test func recordsOfTheSessionAreReadAsThoseOfATerminalAre() async {
        var reports: [ProgramStatus?] = []

        shell.onProgramStatus = { reports.append($0) }

        session.emit(.programStatusChanged([
            RelayProgramStatus(id: "", state: .done, app: "claude-code"),
            RelayProgramStatus(id: "task", state: .blocked, app: nil),
        ]))
        session.emit(.programStatusChanged([RelayProgramStatus(id: "", state: .error, app: nil)]))
        session.emit(.programStatusChanged([]))

        await waitUntil { reports.count == 3 }

        #expect(reports == [
            ProgramStatus(program: "claude-code", activity: .blocked),
            ProgramStatus(program: nil, activity: .failed),
            nil,
        ])
    }

    /// The message is made here, in the person's language, and shown through the
    /// session like everything else the app shows.
    @Test func shellThatCouldNotBeStartedIsSaidInTheTerminal() async throws {
        session.emit(.shellFailedToStart("forkFailed(35)"))

        await waitUntil {
            if case .show = session.calls.last { true } else { false }
        }

        guard case .show(let shown) = try #require(session.calls.last) else {
            Issue.record("The app was to show a message, but was told \(session.calls)")
            return
        }

        let message = String(decoding: shown, as: UTF8.self)

        #expect(message.hasPrefix("\r\n"))
        #expect(message.hasSuffix("\r\n"))
        #expect(message.contains("forkFailed(35)"))
    }

    @Test func endOfTheShellIsReported() async {
        var codes: [Int32?] = []

        shell.onExit = { codes.append($0) }
        session.emit(.shellExited(code: 3))

        await waitUntil { !codes.isEmpty }

        #expect(codes == [3])
    }

    /// The app asks the session to drop a status, and has none once the session says
    /// that no program reports one: the headless terminal has dropped it by then.
    @Test func statusIsGoneWhenTheSessionSaysSoAndNotWhenTheAppAsks() async {
        var reports: [ProgramStatus?] = []

        shell.onProgramStatus = { reports.append($0) }
        session.emit(.programStatusChanged(Self.working))

        await waitUntil { shell.hasProgramStatus }

        shell.clearProgramStatus()

        #expect(session.calls.last == .clearProgramStatus)
        #expect(shell.hasProgramStatus)

        session.emit(.programStatusChanged([]))

        await waitUntil { !shell.hasProgramStatus }

        #expect(!shell.hasProgramStatus)
        #expect(reports == [ProgramStatus(program: "test", activity: .working), nil])
    }

    /// Whether a full-screen program has the terminal is what the session says, so that
    /// it is known also while the tab has no view.
    @Test func fullScreenProgramIsToldByTheSession() async {
        #expect(!shell.isShowingAlternateScreen)

        session.emit(.alternateScreenChanged(true))

        await waitUntil { shell.isShowingAlternateScreen }

        #expect(shell.isShowingAlternateScreen)

        session.emit(.alternateScreenChanged(false))

        await waitUntil { !shell.isShowingAlternateScreen }

        #expect(!shell.isShowingAlternateScreen)
    }

    // MARK: A fresh view, and none

    /// A view as the tab's session makes one: styled, and fed nothing.
    private func freshView() -> RelayedTerminalView {
        let view = RelayedTerminalView(frame: .zero)

        view.config = Self.config

        return view
    }

    /// The paint of a headless terminal of 60 by 12 cells that read `text`, styled as
    /// the window styles a session's: with the palette of a fresh view.
    private func paint(of text: String) -> RelayPaint {
        let headless = ViewlessTerminal(cols: 60, rows: 12)

        if let colors = freshView().windowColors {
            headless.terminal.installPalette(colors: colors.palette.map(\.terminalColor))
        }

        headless.feed(text)

        return headless.paint()
    }

    private func firstLine(of view: RelayedTerminalView) -> String? {
        view.terminalContentSnapshot(region: .all)?.rows.first?.text
    }

    /// Each attach asks for a paint of its own, and the view that was to be attached
    /// last takes over with the last of them: an earlier paint is left unread.
    @Test func everyAttachAsksForItsOwnPaintAndTheLastOneIsRead() async throws {
        let told = session.calls.count
        let first = freshView()
        let second = freshView()

        shell.attach(first)
        shell.attach(second)

        #expect(Array(session.calls.dropFirst(told)) == [.attach, .attach])

        session.emit(.painted(paint(of: "early")))
        session.emit(.shellPrinted(bytes("x"), read: 1))

        await waitUntil { session.calls.last == .giveBack(1) }
        try await Task.sleep(for: .milliseconds(50))

        #expect(shell.terminal === terminal)

        session.emit(.painted(paint(of: "late")))

        await waitUntil { shell.terminal === second }

        #expect(shell.terminal === second)
        #expect(firstLine(of: second) == "late")
        #expect(firstLine(of: first) == "")
    }

    /// What was asked for, in the order it was asked, holds in the end. The paint of
    /// the second Reattach comes after the place where the Detach took the view away,
    /// so the tab ends with a view.
    @Test func reattachDetachReattachEndsWithTheLastView() async {
        var reported: [String] = []
        let first = freshView()
        let second = freshView()

        shell.onAttach = { _, _ in reported.append("attached") }
        shell.onDetach = { reported.append("detached") }

        shell.attach(first)
        shell.detach()
        shell.attach(second)

        session.emit(.painted(paint(of: "one")))
        session.emit(.detached)
        session.emit(.painted(paint(of: "two")))

        await waitUntil { shell.terminal === second }

        #expect(shell.terminal === second)
        #expect(firstLine(of: second) == "two")
        #expect(reported == ["detached", "attached"])
    }

    @Test func reattachThenDetachBeforeThePaintEndsWithoutAView() async {
        var reported: [String] = []
        let fresh = freshView()

        shell.onAttach = { _, _ in reported.append("attached") }
        shell.onDetach = { reported.append("detached") }

        shell.attach(fresh)
        shell.detach()

        session.emit(.painted(paint(of: "one")))
        session.emit(.detached)

        await waitUntil { reported.count == 2 }

        #expect(shell.terminal == nil)
        #expect(reported == ["attached", "detached"])
    }

    @Test func detachThenReattachBeforeTheViewIsGoneEndsWithTheFreshView() async {
        var reported: [String] = []
        let fresh = freshView()

        shell.onAttach = { _, _ in reported.append("attached") }
        shell.onDetach = { reported.append("detached") }

        shell.detach()
        shell.attach(fresh)

        #expect(shell.terminal === terminal)

        session.emit(.detached)
        session.emit(.painted(paint(of: "back")))

        await waitUntil { reported.count == 2 }

        #expect(shell.terminal === fresh)
        #expect(firstLine(of: fresh) == "back")
        #expect(reported == ["detached", "attached"])
    }

    /// The shell ends while a fresh view waits for its paint, right after it started:
    /// the tab stays, and the view that comes shows what the shell left.
    @Test func shellThatEndsBeforeThePaintIsReportedAndTheViewStillTakesOver() async {
        var codes: [Int32?] = []
        let fresh = freshView()

        shell.onExit = { codes.append($0) }
        shell.attach(fresh)

        session.emit(.shellExited(code: 1))
        session.emit(.painted(paint(of: "what the shell left")))

        await waitUntil { shell.terminal === fresh }

        #expect(codes == [1])
        #expect(shell.terminal === fresh)
        #expect(firstLine(of: fresh) == "what the shell left")
    }

    /// The shell ends, and its tab closes with it, while a fresh view waits: the paint
    /// that comes after is for nobody.
    @Test func paintForATabThatClosedWithItsShellIsLeftUnread() async throws {
        let fresh = freshView()

        shell.onExit = { [shell] _ in
            shell.stopReporting()
        }

        shell.attach(fresh)
        session.emit(.shellExited(code: 0))
        session.emit(.painted(paint(of: "late")))

        try await Task.sleep(for: .milliseconds(100))

        #expect(shell.terminal === terminal)
        #expect(firstLine(of: fresh) == "")
    }

    /// Telling the colors takes back what a program set, which the paint is to carry.
    /// So a fresh view tells them only when they are other ones: after a theme changed
    /// while the tab had no view.
    @Test func freshViewTellsItsColorsOnlyWhenTheyAreOtherOnes() throws {
        let told = session.calls.count
        let same = freshView()
        let other = RelayedTerminalView(frame: .zero)

        other.config = Config(values: ["background": ["#ffffff"]])

        shell.attach(same)

        #expect(Array(session.calls.dropFirst(told)) == [.attach])

        // The colors are told before the paint that is to carry them is asked for.
        shell.attach(other)

        #expect(Array(session.calls.dropFirst(told)) == [.attach, .restyle(try #require(other.windowColors)), .attach])
    }

    // MARK: A shell that finds its session again

    /// A tab that comes back from the last launch has no view yet, and its session
    /// has the size its last window told it: nothing is told before a view is there.
    @Test func shellWithoutAViewTellsTheSessionNothingAtFirst() {
        let found = FakeRelaySession()
        let shell = RelayedShell(terminal: nil, session: found)

        #expect(found.calls.isEmpty)
        #expect(shell.terminal == nil)
    }

    /// A shell without a view tells its session the colors in effect, to be taken
    /// only if they are other ones, once for each other colors; one with a view leaves
    /// that to the view.
    @Test func shellWithoutAViewTellsTheColorsInEffect() {
        let found = FakeRelaySession()
        let shell = RelayedShell(terminal: nil, session: found)

        shell.takeColorsInEffect(.sample)
        shell.takeColorsInEffect(.sample)
        shell.takeColorsInEffect(.lightSample)

        #expect(found.calls == [.restyle(.sample, ifChanged: true), .restyle(.lightSample, ifChanged: true)])

        let shown = FakeRelaySession()
        let withView = RelayedShell(terminal: freshView(), session: shown)
        let before = shown.calls

        withView.takeColorsInEffect(.lightSample)

        #expect(shown.calls == before)
    }

    /// The window does not know what the session was styled with before the app was
    /// started. It tells its colors with its first view, and leaves it to the
    /// session to take them only if they are other ones: the same again would take
    /// back what a program set. A later view tells them as any view does.
    @Test func firstViewOfAShellWithoutOneTellsItsColorsToBeTakenIfTheyChanged() throws {
        let found = FakeRelaySession()
        let shell = RelayedShell(terminal: nil, session: found)
        let first = freshView()
        let other = RelayedTerminalView(frame: .zero)

        other.config = Config(values: ["background": ["#ffffff"]])

        shell.attach(first)

        #expect(found.calls == [.restyle(try #require(first.windowColors), ifChanged: true), .attach])

        shell.attach(freshView())
        shell.attach(other)

        #expect(Array(found.calls.dropFirst(2)) == [.attach, .restyle(try #require(other.windowColors)), .attach])
    }

    /// The paint carries the title and the status as they are, which a tab that was
    /// open all along was told as they changed. Whoever follows the attach is handed
    /// both, and they are not reported as changes.
    @Test func attachHandsOnTheTitleAndTheStatusOfThePaint() async {
        var attached: [(String?, ProgramStatus?)] = []
        var reports = 0
        let found = FakeRelaySession()
        let shell = RelayedShell(terminal: nil, session: found)
        let fresh = freshView()
        let headless = ViewlessTerminal(cols: 60, rows: 12)

        headless.feed("\u{1B}]2;build\u{07}\u{1B}]7501;state=done:app=test\u{07}done")

        shell.onAttach = { attached.append(($0, $1)) }
        shell.onProgramStatus = { _ in reports += 1 }
        shell.onTitle = { _ in reports += 1 }
        shell.attach(fresh)
        found.emit(.painted(headless.paint()))

        await waitUntil { !attached.isEmpty }

        #expect(attached.count == 1)
        #expect(attached.first?.0 == "build")
        #expect(attached.first?.1 == ProgramStatus(program: "test", activity: .done))
        #expect(reports == 0)
        #expect(shell.terminal === fresh)
    }

    /// Without a title or a status in the paint, the attach comes with neither.
    @Test func attachOfAPaintWithoutATitleOrAStatusHandsOnNeither() async {
        var attached: [(String?, ProgramStatus?)] = []
        let fresh = freshView()

        shell.onAttach = { attached.append(($0, $1)) }
        shell.attach(fresh)
        session.emit(.painted(paint(of: "plain")))

        await waitUntil { !attached.isEmpty }

        #expect(attached.first?.0 == nil)
        #expect(attached.first?.1 == nil)
    }

    @Test func freshViewReadsThePaintAtItsSizeAndTakesOver() async throws {
        var attached = 0
        var letGo: [RelayedTerminalView] = []
        let fresh = freshView()
        let paint = paint(of: "one\r\ntwo \u{1B}[31mred\u{1B}[0m\u{1B}[?2004h")

        shell.onAttach = { _, _ in attached += 1 }
        shell.onLetGo = { letGo.append($0) }
        shell.attach(fresh)
        session.emit(.painted(paint))

        await waitUntil { attached == 1 }

        #expect(attached == 1)
        #expect(letGo.count == 1)
        #expect(letGo.first === terminal)
        #expect(shell.terminal === fresh)
        #expect(fresh.terminalDimensions == TerminalDimensions(cols: 60, rows: 12))
        #expect(fresh.terminalInputStateSnapshot()?.bracketedPasteMode == true)

        // The view is where the headless terminal was.
        #expect(try #require(fresh.fingerprint).differences(from: #require(paint.fingerprint)).isEmpty)
    }

    /// A window's side that knows nothing of the session, as after the app was started
    /// anew, has all of it once a view is attached: the screen in the view, and what
    /// the session tells along with it. None of that is reported as having just
    /// happened: a program that finished long ago must not be heard again.
    @Test func windowThatKnowsNothingIsCompleteAfterAnAttachAndIsToldNoChange() async {
        var reports = 0
        var titles = 0
        let fresh = freshView()
        let headless = ViewlessTerminal(cols: 60, rows: 12)

        headless.feed("\u{1B}]2;build\u{07}\u{1B}]7501;state=done:app=test\u{07}\u{1B}[?1049hfull screen")

        shell.onProgramStatus = { _ in reports += 1 }
        shell.onTitle = { _ in titles += 1 }

        #expect(!shell.hasProgramStatus)
        #expect(!shell.isShowingAlternateScreen)

        shell.attach(fresh)
        session.emit(.painted(headless.paint()))

        await waitUntil { shell.terminal === fresh }

        #expect(shell.hasProgramStatus)
        #expect(shell.isShowingAlternateScreen)
        #expect(firstLine(of: fresh) == "full screen")
        #expect(reports == 0)
        #expect(titles == 0)
    }

    /// The paint says how things are, also when that is "nothing": a status the
    /// window's side still has from before is gone with it.
    @Test func attachTakesWhatThePaintSaysOverWhatWasKnownBefore() async {
        let fresh = freshView()

        session.emit(.programStatusChanged(Self.working))
        session.emit(.alternateScreenChanged(true))

        await waitUntil { shell.isShowingAlternateScreen }

        shell.attach(fresh)
        session.emit(.painted(paint(of: "plain")))

        await waitUntil { shell.terminal === fresh }

        #expect(!shell.hasProgramStatus)
        #expect(!shell.isShowingAlternateScreen)
    }

    /// What the shell printed before the paint was for the view the tab had, and what
    /// it prints after it is for the fresh one, which has the rest in its paint.
    @Test func outputBeforeThePaintGoesToTheOldViewAndOutputAfterItToTheFreshOne() async {
        let fresh = freshView()

        shell.attach(fresh)
        session.emit(.shellPrinted(bytes("before"), read: 6))
        session.emit(.painted(paint(of: "before")))
        session.emit(.shellPrinted(bytes(" after"), read: 6))

        await waitUntil { firstLine(of: fresh) == "before after" }

        #expect(firstLine == "before")
        #expect(firstLine(of: fresh) == "before after")
    }

    /// The fresh view tells the session its size and its colors from now on, and the
    /// old one tells it nothing more about either.
    @Test func freshViewIsWiredAndTheOldOneNoLongerTellsItsSize() async {
        let fresh = freshView()

        shell.attach(fresh)
        session.emit(.painted(paint(of: "")))

        await waitUntil { shell.terminal === fresh }

        let told = session.calls.count

        terminal.setFrameSize(CGSize(width: 400, height: 300))
        terminal.onResize()
        terminal.onRestyle()

        #expect(session.calls.count == told)

        fresh.onResize()

        #expect(Array(session.calls.dropFirst(told)) == [.resize(fresh.terminalSize)])

        fresh.send(txt: "typed")

        await waitUntil { session.calls.last == .write(bytes("typed")) }

        #expect(session.calls.last == .write(bytes("typed")))
    }

    /// A view answers a hop to the main queue after it was fed. The answers of the
    /// view that just went are still on their way then, and must arrive.
    @Test func lastAnswersOfTheOldViewStillReachTheSession() async {
        let fresh = freshView()

        shell.attach(fresh)
        session.emit(.shellPrinted(bytes("\u{1B}[5n"), read: 4))
        session.emit(.painted(paint(of: "")))

        await waitUntil { session.calls.contains(.write(bytes("\u{1B}[0n"))) && shell.terminal === fresh }

        #expect(session.calls.filter { $0 == .write(bytes("\u{1B}[0n")) }.count == 1)
        #expect(shell.terminal === fresh)
    }

    /// Once its last answers are through, the view that went has no way to the shell
    /// left: it may live on, as the last one that had the keyboard does.
    @Test func oldViewIsCutOffFromTheShellAMomentAfterItWent() async throws {
        let fresh = freshView()

        shell.attach(fresh)
        session.emit(.painted(paint(of: "")))

        await waitUntil { shell.terminal === fresh }
        try await Task.sleep(for: .milliseconds(100))

        let told = session.calls

        terminal.send(txt: "late")

        try await Task.sleep(for: .milliseconds(100))

        #expect(session.calls == told)
    }

    @Test func detachingLeavesTheViewUntilTheSessionSaysFromWhere() async {
        var detached = 0
        var letGo: [RelayedTerminalView] = []

        shell.onDetach = { detached += 1 }
        shell.onLetGo = { letGo.append($0) }
        shell.detach()

        #expect(session.calls.last == .detach)
        #expect(shell.terminal === terminal)

        session.emit(.shellPrinted(bytes("last"), read: 4))
        session.emit(.detached)

        await waitUntil { detached == 1 }

        #expect(firstLine == "last")
        #expect(shell.terminal == nil)
        #expect(letGo.first === terminal)
        #expect(detached == 1)
    }

    /// A shell that prints into a tab without a view is not held back.
    @Test func outputIsGivenBackAlsoWhenTheTabHasNoView() async {
        var prints = 0

        shell.whenShellPrints { prints += 1 }
        session.emit(.detached)
        session.emit(.shellPrinted([], read: 9))

        await waitUntil { session.calls.last == .giveBack(9) }

        #expect(session.calls.last == .giveBack(9))
        #expect(prints == 1)
        #expect(shell.terminal == nil)
    }

    /// There is no view whose terminal could take the text as typing, so the session
    /// gets it as it is.
    @Test func whatTheAppTypesIsWrittenToTheSessionAlsoWithoutAView() async {
        session.emit(.detached)

        await waitUntil { shell.terminal == nil }

        shell.type("claude --resume 1\r")

        #expect(session.calls.last == .write(bytes("claude --resume 1\r")))
    }

    @Test func titleAndEndOfTheShellAreReportedAlsoWithoutAView() async {
        var titles: [String] = []
        var codes: [Int32?] = []

        shell.onTitle = { titles.append($0) }
        shell.onExit = { codes.append($0) }

        session.emit(.detached)
        session.emit(.titleChanged("still here"))
        session.emit(.shellExited(code: 0))

        await waitUntil { !codes.isEmpty }

        #expect(titles == ["still here"])
        #expect(codes == [0])
    }

    /// A tab that has no view gets one: there is no old view to let go of.
    @Test func freshViewOfATabWithoutOneTakesOver() async {
        var letGo = 0
        let fresh = freshView()

        session.emit(.detached)

        await waitUntil { shell.terminal == nil }

        shell.onLetGo = { _ in letGo += 1 }
        shell.attach(fresh)
        session.emit(.painted(paint(of: "back")))

        await waitUntil { shell.terminal === fresh }

        #expect(firstLine(of: fresh) == "back")
        #expect(letGo == 0)
    }

    @Test func tabThatIsGoneAsksForNoViewAndTakesNone() async throws {
        let fresh = freshView()

        shell.stopReporting()

        let told = session.calls

        shell.attach(fresh)
        shell.detach()
        session.emit(.painted(paint(of: "late")))
        session.emit(.detached)

        try await Task.sleep(for: .milliseconds(100))

        #expect(session.calls == told)
        #expect(shell.terminal === terminal)
        #expect(firstLine(of: fresh) == "")
    }

    // MARK: A tab that is gone

    @Test func closedTabTellsTheSessionNothingMore() async throws {
        shell.stopReporting()

        let told = session.calls

        terminal.send(txt: "late")
        shell.type("late")
        terminal.onResize()
        terminal.onRestyle()

        try await Task.sleep(for: .milliseconds(100))

        #expect(session.calls == told)
        #expect(!told.contains(.close))
    }

    /// A shell that still prints is not held back by a tab that is gone.
    @Test func outputIsGivenBackAlsoWhenTheTabIsGone() async {
        shell.stopReporting()
        session.emit(.shellPrinted(bytes("late"), read: 4))

        await waitUntil { session.calls.last == .giveBack(4) }

        #expect(session.calls.last == .giveBack(4))
    }

    /// AppKit keeps the view that last had the keyboard. It must keep neither the
    /// session nor, with it, the shell.
    @Test func viewThatOutlivesItsShellDoesNotKeepTheSession() async {
        let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        weak var session: FakeRelaySession?

        do {
            let fake = FakeRelaySession()

            session = fake
            _ = RelayedShell(terminal: terminal, session: fake)
        }

        await waitUntil { session == nil }

        #expect(session == nil)
        #expect(terminal.window == nil)
    }

    @Test func nothingIsReportedOnceTheTabIsGone() async throws {
        var titles: [String] = []

        shell.onTitle = { titles.append($0) }
        shell.stopReporting()
        session.emit(.titleChanged("late"))

        try await Task.sleep(for: .milliseconds(100))

        #expect(titles.isEmpty)
    }
}
