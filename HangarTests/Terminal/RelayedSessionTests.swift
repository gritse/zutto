//
//  RelayedSessionTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// A session behind the relay that is never started: it has a terminal view and a relay,
/// and no shell. What the app shows in the terminal takes the whole way a shell's output
/// takes: through the inbox and the headless terminal to the view, and from what the
/// view makes of it back to the session.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@MainActor
struct RelayedSessionTests {
    private static let relayed = Config(values: ["experimental-relay": ["true"]])

    @Test func tabOpenedWithTheSettingRunsBehindTheRelay() {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed)

        #expect(session.terminal is RelayedTerminalView)
        #expect(session.shell is RelayedShell)
    }

    @Test func tabOpenedWithoutTheSettingRunsItsShellInTheView() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        #expect(session.terminal is HangarTerminalView)
        #expect(session.shell is DirectShell)
    }

    @Test func settingThatChangesLaterLeavesTheTabAsItWasOpened() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        session.terminal.config = Self.relayed

        #expect(session.terminal is HangarTerminalView)
    }

    @Test func titleSetInTheOutputIsReported() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.shell.show("\u{1B}]2;hello\u{07}")

        await waitUntil { !events.isEmpty }

        #expect(events == [.titleChanged("hello")])
    }

    @Test func statusAProgramReportsIsReported() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed)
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

    @Test func whatTheAppShowsComesInTheOrderItWasShown() async {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        for number in 1...50 {
            session.shell.show("\u{1B}]2;title \(number)\u{07}")
        }

        await waitUntil { events.count == 50 }

        #expect(events == (1...50).map { .titleChanged("title \($0)") })
    }

    @Test func nothingIsReportedOnceTheSessionEnded() async throws {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed)
        var events: [TerminalEvent] = []

        session.onEvent = { _, event in
            events.append(event)
        }

        session.end()
        session.shell.show("\u{1B}]2;hello\u{07}")

        try await Task.sleep(for: .milliseconds(200))

        #expect(events.isEmpty)
    }

    @Test func shellThatWasNeverStartedRunsNothing() {
        let session = TerminalSession(tab: tabID(1, 1), config: Self.relayed)

        #expect(session.runningProcess == nil)
        #expect(session.foregroundProgram == nil)
        #expect(session.currentDirectory == nil)
    }
}
