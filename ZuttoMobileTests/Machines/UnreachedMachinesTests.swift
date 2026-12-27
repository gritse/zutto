//
//  UnreachedMachinesTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// When a machine's list is greyed out.
@MainActor
struct UnreachedMachinesTests {
    private let one = Machine.ID(rawValue: "one")
    private let two = Machine.ID(rawValue: "two")

    @Test func machineInTroubleIsGreyUntilItIsConnected() {
        var unreached = UnreachedMachines()

        unreached.note([one: .troubled(Trouble(.noAnswer)), two: .connected])

        #expect(unreached.contains(one))
        #expect(!unreached.contains(two))

        // Trying it again is no connection yet.
        unreached.note([one: .connecting(.reaching), two: .connected])
        #expect(unreached.contains(one))

        unreached.note([one: .connecting(.agent), two: .connected])
        #expect(unreached.contains(one))

        unreached.note([one: .connected, two: .connected])
        #expect(!unreached.contains(one))
    }

    @Test func machineThatIsOnlyConnectedToAgainIsNotGrey() {
        var unreached = UnreachedMachines()

        unreached.note([one: .connected])
        unreached.note([one: .connecting(.reaching)])
        #expect(!unreached.contains(one))

        unreached.note([one: .updating])
        #expect(!unreached.contains(one))
    }
}
