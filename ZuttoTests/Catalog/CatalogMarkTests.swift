//
//  CatalogMarkTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelayTestSupport

/// How far an app heard what programs on a machine report: the mark of the last event that says
/// so, which it gives back in what it says of itself.
struct CatalogMarkTests {
    private static let machine = CatalogMachine.machine("Work")

    private static func marked(_ mark: String?, _ event: CatalogEvent) -> CatalogAction {
        var event = event

        event.mark = mark

        return .told(machine, event)
    }

    private static let snapshot = CatalogEvent.snapshot(CatalogSamples.catalog(revision: 3))

    @Test func lastMarkIsKept() {
        var state = CatalogState(machines: [Self.machine: MachineCatalog()])

        func take(_ action: CatalogAction) -> String? {
            _ = catalogReduce(catalog: &state, action: action)

            return state.machines[Self.machine]?.mark
        }

        // Before its snapshot an app follows nothing, and has heard nothing.
        #expect(take(Self.marked("a-1", .status([:]))) == nil)
        #expect(take(Self.marked("a-2", Self.snapshot)) == "a-2")
        #expect(take(Self.marked("a-3", .status([CatalogSamples.sessionID: []]))) == "a-3")
        #expect(take(Self.marked(nil, .facts([:]))) == "a-3")

        // As true once the connection ended; and another agent's snapshot begins anew.
        #expect(take(.unreachable(Self.machine, .connectionEnded)) == "a-3")
        #expect(take(Self.marked("b-1", Self.snapshot)) == "b-1")

        // One that gives none, as an older agent, leaves nothing of the one before.
        #expect(take(Self.marked(nil, Self.snapshot)) == nil)
    }
}
