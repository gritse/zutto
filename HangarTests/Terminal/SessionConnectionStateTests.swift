//
//  SessionConnectionStateTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct SessionConnectionStateTests {
    private let state = SessionConnectionState()
    private let atPrompt = ShellProcesses(shell: 500, foreground: 500)

    @Test func connectionThatJustStartedKnowsNothingAndIsNotLost() {
        #expect(state.processes == nil)
        #expect(!state.windowLetGo)
        #expect(state.loss == nil)
    }

    @Test func processesAreTheOnesReportedLast() {
        state.report(atPrompt)
        state.report(ShellProcesses(shell: 500, foreground: 612))

        #expect(state.processes == ShellProcesses(shell: 500, foreground: 612))

        state.report(nil)

        #expect(state.processes == nil)
    }

    @Test(arguments: [SessionLoss.connectionLost, .otherVersion])
    func endThatTheWindowDidNotAskForIsALoss(loss: SessionLoss) {
        state.report(atPrompt)

        #expect(state.connectionEnded(with: loss) == loss)
        #expect(state.loss == loss)
        #expect(state.processes == nil)
    }

    /// Whatever the listener made of the end, a window that let go has lost nothing.
    @Test func endAfterTheWindowLetGoIsNoLoss() {
        state.report(atPrompt)
        state.letGo()

        #expect(state.windowLetGo)
        #expect(state.processes == nil)
        #expect(state.connectionEnded(with: .connectionLost) == nil)
        #expect(state.loss == nil)
    }

    @Test func endWithoutAReasonIsNoLoss() {
        #expect(state.connectionEnded(with: nil) == nil)
        #expect(state.loss == nil)
    }

    /// What is still on its way from a session that is let go of, or lost, is not
    /// what the shell is to the window any more.
    @Test func nothingIsReportedOnceTheConnectionIsOver() {
        state.connectionEnded(with: .connectionLost)
        state.report(atPrompt)

        #expect(state.processes == nil)

        let other = SessionConnectionState()

        other.letGo()
        other.report(atPrompt)

        #expect(other.processes == nil)
    }

    /// A window that lets go of a session it had lost already still has lost it.
    @Test func lettingGoAfterALossKeepsTheLoss() {
        state.connectionEnded(with: .connectionLost)
        state.letGo()

        #expect(state.loss == .connectionLost)
    }
}
