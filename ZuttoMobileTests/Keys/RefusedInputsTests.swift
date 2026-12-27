//
//  RefusedInputsTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// When the finger feels that a key did not count.
@MainActor
struct RefusedInputsTests {
    private let one = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "one")
    private let two = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "two")

    @Test func eachRefusedKeyIsOneMore() {
        let terminal = TabTerminal.preview(isConnectionInDoubt: true)
        let before = RefusedInputs(of: terminal)

        terminal.press(.escape)

        #expect(RefusedInputs(of: terminal).areMore(than: before))
        #expect(!before.areMore(than: before))
    }

    /// Its terminal may have refused more than the one before it on the page.
    @Test func anotherTabRefusedNothingNow() {
        #expect(!RefusedInputs(tab: two, count: 3).areMore(than: RefusedInputs(tab: one, count: 0)))
    }

    /// A terminal that is made anew counts from nought.
    @Test func fewerAreNoRefusal() {
        #expect(!RefusedInputs(tab: one, count: 0).areMore(than: RefusedInputs(tab: one, count: 2)))
    }

    /// Backspace that is held makes ten a second.
    @Test func aRunOfRefusedKeysIsFeltOnce() {
        var runs = RefusalRuns()
        let start = ContinuousClock.now

        for key in 0..<30 {
            runs.note(at: start + .milliseconds(100 * key))
        }

        #expect(runs.count == 1)

        runs.note(at: start + .milliseconds(2900) + RefusalRuns.pause)

        #expect(runs.count == 2)
    }
}
