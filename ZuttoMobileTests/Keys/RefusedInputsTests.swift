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
}
