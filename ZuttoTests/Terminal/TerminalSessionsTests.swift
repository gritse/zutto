//
//  TerminalSessionsTests.swift
//  ZuttoTests
//

import AppKit
import Foundation
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the window's sessions do for a tab on the relay: ask for a session of its
/// own, once, open the tab also when none could be started, find a tab's session
/// again after a launch, and end a session that cannot be told to end. The launcher is
/// a fake, so no process is started, and no shell.
@MainActor
struct TerminalSessionsTests {
    private let launcher = FakeSessionLauncher()
    private let remote = FakeRemoteSessionLauncher()
    private let sessions: TerminalSessions

    private let tab = tabID(1, 1)

    init() {
        sessions = TerminalSessions(launcher: launcher, remote: remote)
    }

    /// Everything a view shows, with no break between its lines: a line that is
    /// wider than the view goes on in the next.
    private func text(of terminal: (any TabTerminal)?) -> String {
        let view = terminal as? RelayedTerminalView

        return (view?.terminalContentSnapshot(region: .all)?.rows.map(\.text) ?? []).joined()
    }

    @Test func tabOnTheRelayGetsASessionOfItsOwnAndStartsItsShellThere() throws {
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        let session = try #require(launcher.sessions[tab])

        guard case .start(let start) = try #require(session.calls.last) else {
            Issue.record("The session was to be told to start the shell, but was told \(session.calls)")
            return
        }

        #expect(launcher.launched == [tab])
        #expect(sessions.terminal(for: tab) is RelayedTerminalView)
        #expect(start.executable?.hasPrefix("/") == true)
        #expect(start.environment?.contains("TERM=xterm-256color") == true)
        #expect(start.name?.hasPrefix("-") == true)
        #expect(start.directory == FileManager.default.homeDirectoryForCurrentUser.path)
        #expect(start.terminalEnvironment == nil)
    }

    @Test func tabThatHasASessionIsNotStartedASecondOne() {
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        #expect(launcher.launched == [tab])
    }

    @Test func eachTabOnTheRelayGetsItsOwnSession() {
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)
        sessions.start(tabID(1, 2), shell: .relayed, config: Config(), directory: nil)

        #expect(launcher.launched == [tab, tabID(1, 2)])
        #expect(launcher.sessions[tab] !== launcher.sessions[tabID(1, 2)])
    }

    /// The tab is closed before its directory was checked, which is done in a task:
    /// so the view never starts its shell, and the test starts none.
    @Test func tabWhoseViewRunsItsShellAsksForNoSession() {
        sessions.start(tab, shell: .direct, config: Config(), directory: "/tmp")

        #expect(launcher.launched.isEmpty)
        #expect(sessions.terminal(for: tab) is ZuttoTerminalView)

        sessions.end(tab)

        #expect(sessions.terminal(for: tab) == nil)
    }

    /// The setting in the tab's config is not what decides: the state did, and said so.
    @Test func settingsAloneAskForNoSession() {
        let relayed = Config(values: ["background-sessions": ["true"]])

        sessions.start(tab, shell: .direct, config: relayed, directory: "/tmp")
        sessions.end(tab)

        #expect(launcher.launched.isEmpty)
    }

    /// No session could be started. The tab opens all the same, on the relay and with
    /// a view that says why, and nothing runs in it: not a session inside the app
    /// either.
    @Test func tabWhoseSessionCouldNotBeStartedOpensAndSaysWhy() async {
        launcher.failure = .spawn(reason: "it is not a program")

        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        await waitUntil { text(of: sessions.terminal(for: tab)).contains("could not be started") }

        #expect(launcher.launched == [tab])
        #expect(sessions.terminal(for: tab) is RelayedTerminalView)
        #expect(text(of: sessions.terminal(for: tab)).contains("could not be started: it is not a program"))
        #expect(sessions.runningProcess(in: tab) == nil)
        #expect(sessions.currentDirectory(in: tab) == nil)

        sessions.end(tab)
    }

    @Test func closingATabEndsItsShellAndLetsGoOfItsSession() throws {
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        let session = try #require(launcher.sessions[tab])

        sessions.end(tab)

        #expect(session.calls.suffix(2) == [.terminate, .close])
        #expect(sessions.terminal(for: tab) == nil)
    }

    // MARK: The session a tab runs in

    /// Everything the sessions reported, with the tab it was about.
    private final class Reported {
        var events: [(tab: WorkspaceTab.ID, event: TerminalEvent)] = []
    }

    private func report(into reported: Reported) {
        sessions.onEvent = { tab, event in
            reported.events.append((tab, event))
        }
    }

    /// The tab is told which session it runs in, to keep it between launches, before
    /// anything else is reported for it.
    @Test func tabOnTheRelayIsToldWhichSessionItRunsIn() throws {
        let reported = Reported()

        report(into: reported)
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        let id = try #require(launcher.started[tab])

        #expect(reported.events.map(\.event) == [.sessionStarted(id)])
        #expect(reported.events.map(\.tab) == [tab])
    }

    @Test func tabWhoseViewRunsItsShellIsToldOfNoSession() {
        let reported = Reported()

        report(into: reported)
        sessions.start(tab, shell: .direct, config: Config(), directory: "/tmp")
        sessions.end(tab)

        #expect(reported.events.isEmpty)
    }

    // MARK: Finding a session again

    private static let saved = SessionID(build: .debug, uuid: UUID())

    /// The tab connects to the session it ran in, has no view yet, and asks the
    /// session for one paint. No shell is started: one runs there.
    @Test func tabThatComesBackFindsItsSessionAndAsksForItsFirstView() throws {
        sessions.rejoin(tab, session: Self.saved, config: Config())

        let session = try #require(launcher.sessions[tab])

        #expect(launcher.calls == [.rejoin(Self.saved, tab)])
        #expect(sessions.terminal(for: tab) == nil)
        #expect(session.calls.last == .attach)
        #expect(session.calls.count == 2)
        #expect(!session.calls.contains { if case .start = $0 { true } else { false } })
    }

    /// A reply to a program reaches the session also while the tab has no view.
    @Test func textTypedIntoATabWithoutAViewReachesItsSession() throws {
        sessions.rejoin(tab, session: Self.saved, config: Config())

        let session = try #require(launcher.sessions[tab])

        sessions.type("\u{1B}]52;c;\u{1B}\\", in: tab)

        #expect(sessions.terminal(for: tab) == nil)
        #expect(session.calls.last == .write(Array("\u{1B}]52;c;\u{1B}\\".utf8)))
    }

    @Test func tabThatHasASessionIsNotConnectedASecondTime() {
        sessions.rejoin(tab, session: Self.saved, config: Config())
        sessions.rejoin(tab, session: Self.saved, config: Config())
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        #expect(launcher.calls == [.rejoin(Self.saved, tab)])
    }

    /// The session paints the tab: the tab has its view, and reports it with what
    /// the paint says.
    @Test func tabThatFoundItsSessionReportsItsViewOnceItWasPainted() async throws {
        let reported = Reported()
        var paint = RelayPaint.sample

        paint.title = "kept"
        report(into: reported)
        sessions.rejoin(tab, session: Self.saved, config: Config())
        try #require(launcher.sessions[tab]).emit(.painted(paint))

        await waitUntil { !reported.events.isEmpty }

        #expect(reported.events.map(\.event) == [.attached(title: "kept", status: ProgramStatus(paint.programStatus))])
        #expect(sessions.terminal(for: tab) is RelayedTerminalView)
    }

    /// The session is gone: the tab reports that, and shows nothing, because what
    /// follows is decided where its state is.
    @Test func tabWhoseSessionIsGoneReportsItAndHasNoView() async {
        let reported = Reported()

        launcher.gone = [Self.saved]
        report(into: reported)
        sessions.rejoin(tab, session: Self.saved, config: Config())

        await waitUntil { !reported.events.isEmpty }

        #expect(reported.events.map(\.event) == [.sessionLost(.unreachable)])
        #expect(sessions.terminal(for: tab) == nil)

        // What the state then asks for: the session that is gone is let go of, and
        // the tab gets a new one, under the same id.
        sessions.end(tab)
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        #expect(launcher.calls == [.rejoin(Self.saved, tab), .launch(tab)])
    }

    // MARK: Ending a session by its process

    /// Which sessions are ended by their process is decided where the tabs' state
    /// is. Here the one that is named is ended, and nothing else happens: the tab's
    /// terminal is as it was, and its session side is told nothing.
    @Test func endingASessionByItsProcessAsksTheLauncherAndTouchesNothingElse() throws {
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil)

        let id = try #require(launcher.started[tab])
        let session = try #require(launcher.sessions[tab])
        let told = session.calls.count

        sessions.endNow(tab, session: id)

        #expect(launcher.calls == [.launch(tab), .end(id)])
        #expect(session.calls.count == told)
        #expect(sessions.terminal(for: tab) != nil)
    }

    // MARK: A tab on another machine

    private static let playground = RemoteMachine.sample(name: "Playground")

    /// A tab on another machine gets its session there, whichever way the state
    /// says its shell runs: there is nothing else for it to run in. Its shell is
    /// chosen on that machine, and nothing on this Mac is started for it.
    @Test(arguments: [TabShellKind.relayed, .direct])
    func tabOnAnotherMachineGetsItsSessionThere(kind: TabShellKind) throws {
        let reported = Reported()

        report(into: reported)
        sessions.start(tab, shell: kind, config: Config(), directory: "/Users/me", on: .machine(Self.playground))

        let session = try #require(remote.sessions[tab])
        let id = try #require(remote.started[tab])

        guard case .start(let start) = try #require(session.calls.last) else {
            Issue.record("The session was to be told to start the shell, but was told \(session.calls)")
            return
        }

        #expect(remote.calls == [.launch(tab, on: Self.playground)])
        #expect(launcher.calls.isEmpty)
        #expect(reported.events.map(\.event) == [.sessionStarted(id)])
        #expect(sessions.terminal(for: tab) is RelayedTerminalView)
        #expect(start.executable == nil)
        #expect(start.directory == nil)
        #expect(start.terminalEnvironment?.contains("TERM=xterm-256color") == true)
    }

    @Test func tabOnAnotherMachineFindsItsSessionThere() throws {
        sessions.rejoin(tab, session: Self.saved, config: Config(), on: .machine(Self.playground))

        #expect(remote.calls == [.rejoin(Self.saved, tab, on: Self.playground)])
        #expect(launcher.calls.isEmpty)
        #expect(try #require(remote.sessions[tab]).calls.last == .attach)
    }

    @Test func sessionOnAnotherMachineIsEndedThere() {
        sessions.endNow(tab, session: Self.saved, on: .machine(Self.playground))

        #expect(remote.calls == [.end(Self.saved, on: Self.playground)])
        #expect(launcher.calls.isEmpty)
    }

    /// A machine that is not reached loses the tab's session as one that could not
    /// be started, and the tab reports it: nothing is started on this Mac instead.
    @Test func tabOnAMachineThatIsNotReachedOpensAndSaysSo() async throws {
        let reported = Reported()

        remote.unreached = [Self.playground.id]
        report(into: reported)
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil, on: .machine(Self.playground))

        let loss = SessionLoss.couldNotStart(FakeRemoteSessionLauncher.notReached)

        await waitUntil { reported.events.contains { $0.event == .sessionLost(loss) } }

        #expect(reported.events.contains { $0.event == .sessionLost(loss) })
        #expect(launcher.calls.isEmpty)
        #expect(sessions.terminal(for: tab) != nil)
    }

    /// Letting go of a tab's session leaves its shell running: the session side is
    /// told that the window lets go, and nothing ends. The tab has no terminal
    /// until it is connected again.
    @Test func lettingGoOfATabsSessionClosesItsConnectionAndEndsNothing() throws {
        sessions.start(tab, shell: .relayed, config: Config(), directory: nil, on: .machine(Self.playground))

        let session = try #require(remote.sessions[tab])

        sessions.letGo(tab)

        #expect(session.calls.last == .close)
        #expect(!session.calls.contains(.terminate))
        #expect(sessions.terminal(for: tab) == nil)
        #expect(remote.calls == [.launch(tab, on: Self.playground)])

        // The tab can be connected again under the same id.
        sessions.rejoin(tab, session: Self.saved, config: Config(), on: .machine(Self.playground))

        #expect(remote.calls == [.launch(tab, on: Self.playground), .rejoin(Self.saved, tab, on: Self.playground)])
    }

    @Test func lettingGoOfATabWithoutASessionDoesNothing() {
        sessions.letGo(tab)

        #expect(remote.calls.isEmpty)
        #expect(launcher.calls.isEmpty)
    }

    /// Closing a tab ends its shell through its session, and asks nothing more of
    /// the launcher, whatever became of the session: a session that has to be ended
    /// by its process is named in an effect of its own.
    @Test(arguments: [SessionLoss.otherVersion, .protocolError, .replaced, .sessionEnded, nil])
    func closingATabNeverEndsASessionByItsProcessByItself(loss: SessionLoss?) async throws {
        let reported = Reported()

        report(into: reported)
        sessions.rejoin(tab, session: Self.saved, config: Config())

        if let loss {
            try #require(launcher.sessions[tab]).lose(loss)

            await waitUntil { reported.events.contains { $0.event == .sessionLost(loss) } }
        }

        sessions.end(tab)

        #expect(launcher.calls == [.rejoin(Self.saved, tab)])
        #expect(sessions.terminal(for: tab) == nil)
    }

    /// A tab whose view runs its shell has no session: only that tab on this Mac is
    /// none.
    @Test func onlyATabWhoseViewRunsItsShellOnThisMacHasNoSession() {
        #expect(!TerminalSessions.runsInASession(.direct, on: .thisMac))
        #expect(TerminalSessions.runsInASession(.relayed, on: .thisMac))
        #expect(TerminalSessions.runsInASession(.direct, on: .machine(Self.playground)))
        #expect(TerminalSessions.runsInASession(.relayed, on: .machine(Self.playground)))
    }

    /// A catalog's tab keeps another Zutto's window when it connects by itself, and
    /// takes the session from it only at the person's Take Back, once.
    @Test func catalogsTabTakesASessionFromAnotherZuttoOnlyAtTakeBack() {
        let work = RemoteMachine.sampleMac()

        sessions.attach(tab, socket: "/tmp/s", config: Config(), on: work)

        #expect(remote.hellos[tab]?.keepsOthers == true)
        #expect(remote.hellos[tab]?.zutto == ThisZutto.id)

        sessions.letGo(tab)
        sessions.takeBack(tab)
        sessions.attach(tab, socket: "/tmp/s", config: Config(), on: work)

        #expect(remote.hellos[tab]?.keepsOthers == nil)
        #expect(remote.hellos[tab]?.zutto == ThisZutto.id)

        sessions.letGo(tab)
        sessions.attach(tab, socket: "/tmp/s", config: Config(), on: work)

        #expect(remote.hellos[tab]?.keepsOthers == true)

        sessions.letGo(tab)
        sessions.rejoin(tab, session: Self.saved, config: Config())

        #expect(launcher.hellos[tab]?.keepsOthers == true)
    }
}
