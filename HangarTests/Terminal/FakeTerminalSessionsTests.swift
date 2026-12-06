//
//  FakeTerminalSessionsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// The fake keeps the promises of the protocol it stands in for, so that store tests that
/// use it say what real sessions do.
@MainActor
struct FakeTerminalSessionsTests {
    private let sessions = FakeTerminalSessions()

    @Test func movedSessionIsRunningUnderItsNewIDWithWhatItPretends() {
        sessions.start(tabID(1, 1), shell: .direct, config: Config(), directory: nil)
        sessions.start(tabID(1, 2), shell: .direct, config: Config(), directory: nil)
        sessions.directories[tabID(1, 1)] = "/tmp"
        sessions.runningProcesses[tabID(1, 1)] = "vim"

        sessions.move(tabID(1, 1), to: tabID(2, 1))

        #expect(sessions.running == [tabID(2, 1), tabID(1, 2)])
        #expect(sessions.directories == [tabID(2, 1): "/tmp"])
        #expect(sessions.runningProcesses == [tabID(2, 1): "vim"])
    }

    @Test func askingForAFreshViewOrForNoneIsRecorded() {
        sessions.reattach(tabID(1, 1))
        sessions.detach(tabID(1, 2))

        #expect(sessions.calls == [.reattach(tabID(1, 1)), .detach(tabID(1, 2))])
    }

    /// A tab that finds its session again has one running, as a tab that got a new
    /// one has, until it is ended.
    @Test func sessionThatWasFoundAgainIsRunningUntilItIsEnded() {
        let session = SessionID(build: .debug, uuid: UUID())

        sessions.rejoin(tabID(1, 1), session: session, config: Config())

        #expect(sessions.running == [tabID(1, 1)])

        sessions.end(tabID(1, 1))

        #expect(sessions.running.isEmpty)
        #expect(sessions.calls == [.rejoin(tabID(1, 1), session: session), .end(tabID(1, 1))])
    }

    @Test func endingASessionByItsProcessIsRecordedAndLeavesTheTabRunning() {
        let session = SessionID(build: .debug, uuid: UUID())

        sessions.start(tabID(1, 2), shell: .relayed, config: Config(), directory: nil)
        sessions.endNow(tabID(1, 2), session: session)

        #expect(sessions.calls.last == .endNow(tabID(1, 2), session: session))
        #expect(sessions.running == [tabID(1, 2)])
    }

    @Test func movingATabWithoutASessionChangesNothing() {
        sessions.start(tabID(2, 1), shell: .direct, config: Config(), directory: nil)
        sessions.directories[tabID(2, 1)] = "/tmp"

        sessions.move(tabID(1, 1), to: tabID(2, 1))

        #expect(sessions.running == [tabID(2, 1)])
        #expect(sessions.directories == [tabID(2, 1): "/tmp"])
    }

    @Test func movingOntoAnIDThatHasASessionChangesNothing() {
        sessions.start(tabID(1, 1), shell: .direct, config: Config(), directory: nil)
        sessions.start(tabID(2, 1), shell: .direct, config: Config(), directory: nil)
        sessions.directories[tabID(1, 1)] = "/tmp"
        sessions.directories[tabID(2, 1)] = "/var"

        sessions.move(tabID(1, 1), to: tabID(2, 1))

        #expect(sessions.running == [tabID(1, 1), tabID(2, 1)])
        #expect(sessions.directories == [tabID(1, 1): "/tmp", tabID(2, 1): "/var"])
    }
}
