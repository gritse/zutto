//
//  TerminalSessionTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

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

    /// The session keeps the settings, and not only the view: a tab behind the relay
    /// styles the view it gets next with them.
    @Test(arguments: [false, true])
    func otherSettingsStyleTheViewAndAreKept(isRelayed: Bool) {
        let opened = Config(values: ["experimental-relay": [isRelayed ? "true" : "false"]])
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

    @Test func movedSessionWithoutAReportThatWaitsSchedulesNone() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        session.move(to: tabID(2, 3))

        #expect(!session.afterReturn.isScheduled(tabID(2, 3)))
    }
}
