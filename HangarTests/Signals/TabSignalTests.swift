//
//  TabSignalTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// Which signal is the more urgent one, and which signal a reason for attention gives.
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

    @Test(arguments: [
        (TabSignal.idle, false),
        (.finished, false),
        (.working, true),
        (.failed, false),
        (.needsInput, false),
    ])
    func onlyWorkInProgressPulses(signal: TabSignal, expected: Bool) {
        #expect(signal.isPulsing == expected)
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
