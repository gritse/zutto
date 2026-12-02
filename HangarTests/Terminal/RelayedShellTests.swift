//
//  RelayedShellTests.swift
//  HangarTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Hangar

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

    /// The records a terminal makes of a report with the status protocol, as the
    /// session side hands them on.
    private func records(_ report: String) -> [TerminalProgramStatus] {
        let host = RelayScreenHost()
        let terminal = Terminal(delegate: host)

        terminal.feed(text: "\u{1B}]7501;\(report)\u{07}")

        return host.programStatus
    }

    // MARK: To the session

    /// The shell's pty has to have the view's size from the start, and the headless
    /// terminal the view's colors before a program can ask for them.
    @Test func sessionKnowsTheSizeAndTheColorsWhenTheShellStarts() throws {
        let colors = try #require(terminal.windowColors)

        shell.start(executable: "/bin/zsh", environment: [], name: "-zsh", directory: "/tmp")

        let resizes = session.calls.filter { if case .resize = $0 { true } else { false } }

        #expect(session.calls.last == .start(executable: "/bin/zsh", name: "-zsh", directory: "/tmp"))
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
        var reports: [[TerminalProgramStatus]] = []
        let working = records("state=working:app=test")

        shell.onProgramStatus = { reports.append($0) }

        session.emit(.shellPrinted(bytes("\u{1B}]7501;state=working:app=test\u{07}"), read: 31))

        await waitUntil { session.calls.last == .giveBack(31) }
        try await Task.sleep(for: .milliseconds(100))

        #expect(reports.isEmpty)
        #expect(!shell.hasProgramStatus)

        session.emit(.programStatusChanged(working))

        await waitUntil { !reports.isEmpty }

        #expect(reports == [working])
        #expect(shell.hasProgramStatus)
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

    /// The view drops a status when the session says so, not when the app asks: the
    /// headless terminal has dropped it by then, and the view has shown everything the
    /// shell printed before.
    @Test func statusIsDroppedInTheViewWhenTheSessionHandsThatOn() async {
        session.emit(.shellPrinted(bytes("\u{1B}]7501;state=working:app=test\u{07}"), read: 31))
        session.emit(.programStatusChanged(records("state=working:app=test")))

        await waitUntil { shell.hasProgramStatus }

        shell.clearProgramStatus()

        #expect(session.calls.last == .clearProgramStatus)
        #expect(shell.hasProgramStatus)
        #expect(!terminal.programStatusRecords.isEmpty)

        session.emit(.programStatusCleared)
        session.emit(.programStatusChanged([]))

        await waitUntil { !shell.hasProgramStatus }

        #expect(!shell.hasProgramStatus)
        #expect(terminal.programStatusRecords.isEmpty)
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
