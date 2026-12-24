//
//  TerminalSessionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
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

    // MARK: The title

    /// A long settle, for a test of what never comes to be passed on.
    private static let neverInATest = TitleSettle.Times(delay: .seconds(600), longest: .seconds(600))

    private static let shortSettle = TitleSettle.Times(delay: .milliseconds(20), longest: .milliseconds(200))

    /// How long a test waits for a title: at the start of a full run the main actor
    /// is busy for seconds.
    private static let patience = Duration.seconds(60)

    @Test func titleIsReportedOnceItHeld() async {
        let remote = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: remote, settle: Self.shortSettle)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in events.append(event) }
        remote.emit(.titleChanged("vim"))

        await waitUntil(timeout: Self.patience) { !events.isEmpty }

        #expect(events == [.titleChanged("vim")])
    }

    /// A command that is over at once: its title, and none again at the prompt. The
    /// status that follows them says that the session has read both.
    @Test func titleOfACommandThatIsOverAtOnceIsNotReported() async {
        let remote = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: remote, settle: Self.shortSettle)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in events.append(event) }
        remote.emit(.titleChanged(""))

        await waitUntil(timeout: Self.patience) { !events.isEmpty }

        remote.emit(.titleChanged("ls"))
        remote.emit(.titleChanged(""))
        remote.emit(.programStatusChanged([]))

        await waitUntil(timeout: Self.patience) { events.count == 2 }
        await waitUntil(timeout: Self.patience) { session.titleSettle.isIdle }

        #expect(events == [.titleChanged(""), .programStatusChanged(nil)])
    }

    @Test func titleThatWaitsIsNotReportedOnceTheSessionEnded() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: FakeRelaySession(), settle: Self.shortSettle)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in events.append(event) }
        session.titleSettle.take("vim")
        session.end()

        await waitUntil(timeout: Self.patience) { session.titleSettle.isIdle }

        #expect(events.isEmpty)
    }

    @Test func titleThatWaitsIsNotReportedOnceTheSessionWasLetGoOf() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: FakeRelaySession(), settle: Self.shortSettle)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in events.append(event) }
        session.titleSettle.take("vim")
        session.letGo()

        await waitUntil(timeout: Self.patience) { session.titleSettle.isIdle }

        #expect(events.isEmpty)
    }

    /// The title of `exit` itself, set as the shell ends.
    @Test func titleThatWaitsIsNotReportedOnceTheShellEnded() async {
        let remote = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: remote, settle: Self.neverInATest)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in events.append(event) }
        session.titleSettle.take("exit")
        remote.emit(.shellExited(code: 0))

        await waitUntil(timeout: Self.patience) { !events.isEmpty }
        await waitUntil(timeout: Self.patience) { session.titleSettle.isIdle }

        #expect(session.titleSettle.isIdle)
        #expect(events == [.exited(code: 0, ranFor: nil)])
    }

    @Test func titleThatWaitsWhenTheTabMovesIsReportedWithItsNewID() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), session: FakeRelaySession(), settle: Self.shortSettle)
        var reports: [WorkspaceTab.ID] = []

        session.onEvent = { tab, _ in reports.append(tab) }
        session.titleSettle.take("vim")
        session.move(to: tabID(2, 3))

        await waitUntil(timeout: Self.patience) { session.titleSettle.isIdle }

        #expect(reports == [tabID(2, 3)])
    }

    /// A tab may take its title from the paint of a fresh view, so the title that
    /// comes after one is reported whatever was reported before.
    @Test func titleReportedBeforeAFreshViewIsReportedAgainAfterIt() async {
        let found = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Config(), rejoining: found, settle: Self.shortSettle)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in events.append(event) }
        found.emit(.titleChanged("vim"))

        await waitUntil(timeout: Self.patience) { events.count == 1 }

        session.reattach()
        found.emit(.painted(.sample))

        await waitUntil(timeout: Self.patience) { events.count == 2 }

        found.emit(.titleChanged("vim"))

        await waitUntil(timeout: Self.patience) { events.count == 3 }

        #expect(events.first == .titleChanged("vim"))
        #expect(events.last == .titleChanged("vim"))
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
