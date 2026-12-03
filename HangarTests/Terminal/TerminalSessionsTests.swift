//
//  TerminalSessionsTests.swift
//  HangarTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Hangar

/// What the window's sessions do for a tab on the relay: ask for a session of its
/// own, once, and open the tab also when none could be started. The launcher is a
/// fake, so no process is started, and no shell.
@MainActor
struct TerminalSessionsTests {
    private let launcher = FakeSessionLauncher()
    private let sessions: TerminalSessions

    private let tab = tabID(1, 1)

    init() {
        sessions = TerminalSessions(launcher: launcher)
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

        guard case .start(_, let name, let directory) = try #require(session.calls.last) else {
            Issue.record("The session was to be told to start the shell, but was told \(session.calls)")
            return
        }

        #expect(launcher.launched == [tab])
        #expect(sessions.terminal(for: tab) is RelayedTerminalView)
        #expect(name.hasPrefix("-"))
        #expect(directory == FileManager.default.homeDirectoryForCurrentUser.path)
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
        #expect(sessions.terminal(for: tab) is HangarTerminalView)

        sessions.end(tab)

        #expect(sessions.terminal(for: tab) == nil)
    }

    /// The setting in the tab's config is not what decides: the state did, and said so.
    @Test func settingsAloneAskForNoSession() {
        let relayed = Config(values: ["experimental-relay": ["true"]])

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
        #expect(launcher.sessions.isEmpty)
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
}
