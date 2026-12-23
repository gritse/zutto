//
//  TerminalSessionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A session that is never started: it has a terminal view, and no shell.
@MainActor
struct TerminalSessionTests {
    @Test func movedSessionReportsWithItsNewID() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        session.move(to: tabID(2, 3))

        #expect(session.tab == tabID(2, 3))
    }

    @Test func reportOfACommandThatWaitsWhenTheTabMovesWaitsUnderTheNewID() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        session.reportCommandSoon()
        session.move(to: tabID(2, 3))

        #expect(session.afterReturn.isScheduled(tabID(2, 3)))
        #expect(!session.afterReturn.isScheduled(tabID(1, 1)))
    }

    /// In a split only the focused pane's view takes the keyboard when it lands in the
    /// window; one whose window says nothing of the focus does, as a tab's always did.
    @Test func onlyTheFocusedPanesViewTakesTheKeyboardOnArrival() throws {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())
        let terminal = try #require(session.terminal)

        #expect(terminal.takesKeyboardOnArrival())

        session.focusedTab = { tabID(1, 2) }

        #expect(!terminal.takesKeyboardOnArrival())

        session.focusedTab = { tabID(1, 1) }

        #expect(terminal.takesKeyboardOnArrival())
    }

    /// A view that takes the keyboard reports its tab focused.
    @Test func aViewThatTakesTheKeyboardReportsItsTabFocused() throws {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())
        let terminal = try #require(session.terminal)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        terminal.keyboardTaken()

        #expect(events == [.focused])
    }

    /// The session keeps the settings, and not only the view: a tab behind the relay
    /// styles the view it gets next with them.
    @Test(arguments: [false, true])
    func otherSettingsStyleTheViewAndAreKept(isRelayed: Bool) {
        let opened = Config(values: ["background-sessions": [isRelayed ? "true" : "false"]])
        let session = TerminalSession(tab: tabID(1, 1), config: opened, session: isRelayed ? SessionClient.inApp() : nil)
        let blue = Config(values: ["background": ["#102030"]])

        #expect(session.terminal?.config == opened)

        session.apply(blue)

        #expect(session.config == blue)
        #expect(session.terminal?.config == blue)
    }

    /// A tab that finds its session again has no view, and its shell runs already:
    /// nothing starts one, and nothing is known of when it started.
    @Test func sessionThatIsFoundAgainHasNoViewAndStartsNoShell() {
        let found = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), rejoining: found)

        #expect(session.terminal == nil)
        #expect(session.relayed != nil)
        #expect(session.shellStartedAt == nil)
        #expect(found.calls.isEmpty)
    }

    /// Its first view is asked of the session once, styled with the settings, and
    /// reported when the session has painted it, with what the paint says.
    @Test func sessionThatIsFoundAgainAsksForOnePaintAndReportsItsView() async throws {
        let found = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), rejoining: found)
        var events: [TerminalEvent] = []
        var paint = RelayPaint.sample

        paint.title = "kept"
        session.onEvent = { _, event in events.append(event) }
        session.reattach()

        #expect(found.calls.count == 2)
        #expect(found.calls.last == .attach)

        found.emit(.painted(paint))

        await waitUntil { !events.isEmpty }

        #expect(events == [.attached(title: "kept", status: ProgramStatus(paint.programStatus))])
        #expect(session.terminal is RelayedTerminalView)
        #expect(session.terminal?.config == Config())
        #expect(!found.calls.contains { if case .start = $0 { true } else { false } })
    }

    /// The setting that asks for the comparison reaches the tab's shell, also when
    /// it is read again later.
    @Test func settingThatComparesRepaintsReachesTheShell() {
        let comparing = Config(values: ["experimental-relay-compare": ["true"]])
        let session = TerminalSession(tab: tabID(1, 1), config: comparing, session: FakeRelaySession())

        #expect(session.relayed?.comparesRepaints == true)

        session.apply(Config())

        #expect(session.relayed?.comparesRepaints == false)
    }

    // MARK: A shell on another machine

    /// A session on another machine reports that machine's process ids. Here they
    /// are the test's own process, about which this Mac's system has everything to
    /// say: its name, its program and its folder. None of it is the tab's.
    @Test func shellOnAnotherMachineIsNeverLookedUpOnThisMac() {
        let remote = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: remote)
        let ownProcess = ProcessInfo.processInfo.processIdentifier

        remote.isOnThisMac = false
        remote.isRunning = true
        remote.processes = ShellProcesses(shell: getppid(), foreground: ownProcess)

        // What this Mac's system would say of those numbers, were it asked.
        #expect(ProcessInspector.foregroundProgram(of: ShellProcesses(shell: getppid(), foreground: ownProcess)) != nil)
        #expect(ProcessInspector.runningProcess(of: ShellProcesses(shell: getppid(), foreground: ownProcess)) != nil)

        #expect(session.shell.localProcesses == nil)
        #expect(session.foregroundProgram == nil)
        #expect(session.currentDirectory == nil)
        #expect(session.runningProcess == "a program on the remote machine")

        // At its prompt nothing runs in it, as far as its session says: a job in
        // the background there is not seen.
        remote.processes = ShellProcesses(shell: getpid(), foreground: getpid())

        #expect(session.runningProcess == nil)
        #expect(session.foregroundProgram == nil)
        #expect(session.currentDirectory == nil)

        // And nothing runs in a shell that does not.
        remote.isRunning = false
        remote.processes = nil

        #expect(session.runningProcess == nil)
    }

    /// The same session on this Mac is asked about, as before.
    @Test func shellOnThisMacIsLookedUp() {
        let local = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: local)
        let ownProcess = ProcessInfo.processInfo.processIdentifier

        local.isRunning = true
        local.processes = ShellProcesses(shell: getppid(), foreground: ownProcess)

        #expect(session.shell.localProcesses == local.processes)
        #expect(session.foregroundProgram?.pid == ownProcess)
        #expect(session.runningProcess != nil)
        #expect(session.runningProcess != "a program on the remote machine")
    }

    @Test func movedSessionWithoutAReportThatWaitsSchedulesNone() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        session.move(to: tabID(2, 3))

        #expect(!session.afterReturn.isScheduled(tabID(2, 3)))
    }
}
