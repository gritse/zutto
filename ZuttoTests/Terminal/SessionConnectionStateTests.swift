//
//  SessionConnectionStateTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

struct SessionConnectionStateTests {
    private let state = SessionConnectionState()
    private let atPrompt = ShellProcesses(shell: 500, foreground: 500)

    @Test func connectionThatJustStartedIsOpenKnowsNoShellAndIsNotLost() {
        #expect(state.phase == .open(nil))
        #expect(state.processes == nil)
        #expect(state.loss == nil)
    }

    @Test func processesAreTheOnesReportedLast() {
        state.report(atPrompt)
        state.report(ShellProcesses(shell: 500, foreground: 612))

        #expect(state.processes == ShellProcesses(shell: 500, foreground: 612))

        state.report(nil)

        #expect(state.phase == .open(nil))
    }

    @Test(arguments: [SessionLoss.sessionEnded, .otherVersion])
    func endThatTheWindowDidNotAskForIsALoss(loss: SessionLoss) {
        state.report(atPrompt)

        #expect(state.connectionEnded(with: loss) == loss)
        #expect(state.phase == .lost(loss))
        #expect(state.loss == loss)
        #expect(state.processes == nil)
    }

    /// Whatever the listener made of the end, a window that let go has lost nothing.
    @Test func endAfterTheWindowLetGoIsNoLoss() {
        state.report(atPrompt)
        state.letGo()

        #expect(state.phase == .letGo)
        #expect(state.processes == nil)
        #expect(state.connectionEnded(with: .sessionEnded) == nil)
        #expect(state.phase == .letGo)
        #expect(state.loss == nil)
    }

    /// What is still on its way from a session that is let go of, or lost, is not
    /// what the shell is to the window any more.
    @Test func nothingIsReportedOnceTheConnectionIsOver() {
        _ = state.connectionEnded(with: .sessionEnded)
        state.report(atPrompt)

        #expect(state.processes == nil)
        #expect(state.loss == .sessionEnded)

        let other = SessionConnectionState()

        other.letGo()
        other.report(atPrompt)

        #expect(other.processes == nil)
        #expect(other.phase == .letGo)
    }

    /// A connection ends once. Should it be said twice, the first reason holds.
    @Test func lossThatIsSaidTwiceIsTheFirstOne() {
        _ = state.connectionEnded(with: .otherVersion)

        #expect(state.connectionEnded(with: .sessionEnded) == .otherVersion)
        #expect(state.loss == .otherVersion)
    }

    /// A window that lets go of a session it had lost has let go: there is no loss
    /// to say any more, as for any session the window let go of.
    @Test func lettingGoOfALostSessionLeavesNoLoss() {
        _ = state.connectionEnded(with: .sessionEnded)
        state.letGo()

        #expect(state.phase == .letGo)
        #expect(state.loss == nil)
    }

    /// That this app told the session to end is kept apart from how the connection
    /// then ends: it only says that the end is the one that was asked for.
    @Test func sessionThatWasToldToEndIsKnownAsSuch() {
        #expect(!state.wasToldToEnd)

        state.sessionWasToldToEnd()

        #expect(state.wasToldToEnd)
        #expect(state.connectionEnded(with: .sessionEnded) == .sessionEnded)
        #expect(state.wasToldToEnd)
    }
}
