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
    @Test(arguments: [Config(), Config(values: ["experimental-relay": ["true"]])])
    func otherSettingsStyleTheViewAndAreKept(opened: Config) {
        let session = TerminalSession(tab: tabID(1, 1), config: opened)
        let blue = Config(values: ["background": ["#102030"]])

        #expect(session.terminal?.config == opened)

        session.apply(blue)

        #expect(session.config == blue)
        #expect(session.terminal?.config == blue)
    }

    @Test func movedSessionWithoutAReportThatWaitsSchedulesNone() {
        let session = TerminalSession(tab: tabID(1, 1), config: Config())

        session.move(to: tabID(2, 3))

        #expect(!session.afterReturn.isScheduled(tabID(2, 3)))
    }
}
