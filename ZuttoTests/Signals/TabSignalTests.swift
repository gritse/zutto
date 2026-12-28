//
//  TabSignalTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

/// Which signal is the more urgent one, which signal a reason for attention gives, and
/// which a program's status does.
struct TabSignalTests {
    @Test func signalsAreOrderedByUrgency() {
        let signals: [TabSignal] = [.failed, .idle, .needsInput, .working, .finished]

        #expect(signals.sorted() == [.idle, .finished, .working, .failed, .needsInput])
    }

    @Test(arguments: [
        (Attention.finished, TabSignal.finished),
        (.failed, .failed),
        (.needsInput, .needsInput),
    ])
    func reasonForAttentionGivesItsSignal(attention: Attention, expected: TabSignal) {
        #expect(TabSignal(attention) == expected)
    }

    @Test func noStatusGivesNoSignal() {
        #expect(TabSignal(nil, outcomeWasSeen: false) == nil)
        #expect(TabSignal(nil, outcomeWasSeen: true) == nil)
    }

    @Test(arguments: [
        (ProgramActivity.idle, TabSignal.idle),
        (.working, .working),
        (.blocked, .needsInput),
        (.done, .finished),
        (.failed, .failed),
    ])
    func aStatusNobodySawGivesItsSignal(activity: ProgramActivity, expected: TabSignal) {
        #expect(TabSignal(.claudeCode(activity), outcomeWasSeen: false) == expected)
    }

    /// A program that finished or failed has told its news once it was seen; one that
    /// needs input goes on waiting.
    @Test(arguments: [
        (ProgramActivity.idle, TabSignal.idle),
        (.working, .working),
        (.blocked, .needsInput),
        (.done, .idle),
        (.failed, .idle),
    ])
    func anOutcomeThatWasSeenIsIdleAgain(activity: ProgramActivity, expected: TabSignal) {
        #expect(TabSignal(.claudeCode(activity), outcomeWasSeen: true) == expected)
    }

    @Test(arguments: [
        (TabSignal.idle, false),
        (.finished, false),
        (.working, true),
        (.failed, false),
        (.needsInput, false),
    ])
    func onlyWorkInProgressPulses(signal: TabSignal, expected: Bool) {
        #expect(signal.pulses(reducingMotion: false) == expected)
    }

    @Test func nothingPulsesWithReduceMotion() {
        #expect(!TabSignal.working.pulses(reducingMotion: true))
    }

    @Test(arguments: [
        (TabSignal.idle, false),
        (.finished, false),
        (.working, false),
        (.failed, false),
        (.needsInput, true),
    ])
    func onlyTheSignalThatNeedsThePersonHasAHalo(signal: TabSignal, expected: Bool) {
        #expect(signal.hasHalo == expected)
    }
}
