//
//  RelayedSessionTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A session behind the relay that is never started: it has a terminal view and a relay,
/// and no shell. What the app shows in the terminal takes the whole way a shell's output
/// takes: through the inbox and the headless terminal to the view, and from what the
/// view makes of it back to the session.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@MainActor
struct RelayedSessionTests {
    private static let relayed = Config(values: ["background-sessions": ["true"]])

    @Test func sessionThatIsHandedASessionSideRunsBehindTheRelay() {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())

        #expect(session.terminal is RelayedTerminalView)
        #expect(session.shell is RelayedShell)
    }

    /// Every tab on the relay speaks the session protocol to its session, also while
    /// the session runs inside the app.
    @Test func sessionOfATabOnTheRelayIsSpokenToThroughTheProtocol() {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())

        #expect(session.relayed?.session is SessionClient)
    }

    /// The session side can still be called as it is, which tests of a relayed shell
    /// may do: what the app shows comes back the same way.
    @Test func relayedShellAlsoWorksOnASessionItCallsDirectly() async {
        let terminal = RelayedTerminalView(frame: .zero)
        let shell = RelayedShell(terminal: terminal, session: RelaySession())
        var titles: [String] = []

        shell.onTitle = { titles.append($0) }
        shell.show("\u{1B}]2;direct\u{07}")

        await waitUntil { !titles.isEmpty }

        #expect(titles == ["direct"])
    }

    @Test func sessionThatIsHandedNoSessionSideRunsItsShellInTheView() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        #expect(session.terminal is ZuttoTerminalView)
        #expect(session.shell is DirectShell)
        #expect(session.relayed == nil)
    }

    /// The session does not read the setting: what it is handed says which way its
    /// shell runs, and whoever made it took that from the state.
    @Test func settingAloneDoesNotPutASessionBehindTheRelay() {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed)

        #expect(session.terminal is ZuttoTerminalView)
        #expect(session.shell is DirectShell)
    }

    /// A tab whose session went away stays open, and is told nothing that would close
    /// it: nobody knows that its shell ended. It reports that its session is gone,
    /// and has nothing running to ask about.
    @Test func tabWhoseSessionWentAwayReportsThatAndNoEndOfItsShell() async {
        let fake = FakeRelaySession()
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: fake)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        fake.isRunning = true
        fake.processes = ShellProcesses(shell: 500, foreground: 612)
        fake.lose(.sessionEnded)

        await waitUntil { session.relayed?.loss != nil }

        #expect(events == [.sessionLost(.sessionEnded)])
        #expect(session.terminal != nil)
        #expect(session.runningProcess == nil)
        #expect(session.foregroundProgram == nil)
    }

    /// A tab whose session could not be started has a view all the same, to say so in.
    @Test func tabWhoseSessionCouldNotBeStartedHasAViewAndNoShell() async {
        let lost = SessionClient()
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: lost)

        lost.lose(.couldNotStart(.spawn(reason: "its program is not in the app")))
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.start(in: nil)

        await waitUntil { session.relayed?.loss != nil }

        #expect(session.terminal is RelayedTerminalView)
        #expect(session.runningProcess == nil)
        #expect(events == [.sessionLost(.couldNotStart(.spawn(reason: "its program is not in the app")))])

        session.end()
    }

    @Test func settingThatChangesLaterLeavesTheTabAsItWasOpened() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        session.apply(Self.relayed)

        #expect(session.terminal is ZuttoTerminalView)
    }

    @Test func titleSetInTheOutputIsReported() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.shell.show("\u{1B}]2;hello\u{07}")

        await waitUntil { !events.isEmpty }

        #expect(events == [.titleChanged("hello")])
    }

    @Test func statusAProgramReportsIsReported() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.shell.show("\u{1B}]7501;state=working:app=test\u{07}")

        await waitUntil { !events.isEmpty }

        #expect(events == [
            .programStatusChanged(ProgramStatus(program: "test", activity: .working, tasks: [])),
        ])
    }

    /// The titles are read where the shell tells them: the session passes on only
    /// the last of a burst (`TitleSettle`).
    @Test func whatTheAppShowsComesInTheOrderItWasShown() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var titles: [String] = []

        session.shell.onTitle = { title in
            titles.append(title)
        }

        for number in 1...50 {
            session.shell.show("\u{1B}]2;title \(number)\u{07}")
        }

        await waitUntil(timeout: .seconds(60)) { titles.count == 50 }

        #expect(titles == (1...50).map { "title \($0)" })
    }

    @Test func nothingIsReportedOnceTheSessionEnded() async throws {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.end()
        session.shell.show("\u{1B}]2;hello\u{07}")

        try await Task.sleep(for: .milliseconds(200))

        #expect(events.isEmpty)
    }

    // MARK: A fresh view, and none

    private func firstLine(of session: TerminalSession) -> String? {
        session.terminal?.terminalContentSnapshot(region: .all)?.rows.first?.text
    }

    /// The whole way: the session asks its relay, the headless terminal is painted,
    /// and a fresh view reads the paint and takes the place of the one before.
    @Test func reattachingGivesTheTabAnotherViewThatShowsWhatTheOneBeforeDid() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        let first = session.terminal
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.shell.show("shown before")
        session.reattach()

        await waitUntil { !events.isEmpty }

        #expect(events == [.attached(title: nil, status: nil)])
        #expect(session.terminal != nil)
        #expect(session.terminal !== first)
        #expect(session.terminal is RelayedTerminalView)
        #expect(session.terminal?.config == Self.relayed)
        #expect(firstLine(of: session) == "shown before")
        #expect(first?.superview == nil)
    }

    @Test func viewThatComesAfterAReattachShowsWhatIsPrintedNext() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.shell.show("one ")
        session.reattach()
        session.shell.show("two")

        await waitUntil { firstLine(of: session) == "one two" }

        #expect(events == [.attached(title: nil, status: nil)])
        #expect(firstLine(of: session) == "one two")
    }

    @Test func detachingLeavesTheTabWithoutAView() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.detach()

        await waitUntil { !events.isEmpty }

        #expect(events == [.detached])
        #expect(session.terminal == nil)
    }

    /// The headless terminal reads on, and the session tells what it learns.
    @Test func titleSetWhileTheTabHasNoViewIsReportedAndShownByTheNextView() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.detach()
        session.shell.show("\u{1B}]2;unseen\u{07}printed unseen")

        await waitUntil { events.count == 2 }

        #expect(events == [.detached, .titleChanged("unseen")])

        session.reattach()

        await waitUntil { events.count == 3 }

        #expect(events.last == .attached(title: "unseen", status: nil))
        #expect(firstLine(of: session) == "printed unseen")
    }

    /// The settings may change while the tab has no view. The next view has them.
    @Test func viewThatComesBackIsStyledWithTheSettingsOfThatMoment() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        let blue = Config(values: ["background-sessions": ["true"], "background": ["#102030"]])
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.detach()

        await waitUntil { events == [.detached] }

        session.apply(blue)
        session.reattach()

        await waitUntil { events.count == 2 }

        #expect(session.terminal?.config == blue)
    }

    @Test func detachedSessionEndsWithoutAView() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.detach()

        await waitUntil { !events.isEmpty }

        session.end()
        session.reattach()

        #expect(session.terminal == nil)
        #expect(events == [.detached])
    }

    /// A tab that runs its own shell has the one view it was opened with.
    @Test func tabWithoutTheRelayKeepsItsView() async throws {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())
        let view = session.terminal
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.reattach()
        session.detach()

        try await Task.sleep(for: .milliseconds(100))

        #expect(events.isEmpty)
        #expect(session.terminal === view)
    }

    @Test func shellThatWasNeverStartedRunsNothing() {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed, session: SessionClient.inApp())

        #expect(session.runningProcess == nil)
        #expect(session.foregroundProgram == nil)
        #expect(session.currentDirectory == nil)
    }
}
