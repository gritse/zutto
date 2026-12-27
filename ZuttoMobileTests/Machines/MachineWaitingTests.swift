//
//  MachineWaitingTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What is said under a machine's name beside its spinner, and when there is neither.
@MainActor
struct MachineWaitingTests {
    private func waiting(_ standing: Standing, items: [PreviewItem]?) throws -> String? {
        let store = ZuttoStore.preview([PreviewMachine("Studio", standing: standing, items: items)])

        return try #require(store.machines.first).waiting.map { String(localized: $0) }
    }

    @Test func machineWithoutAListIsConnectedToAndOneWithAListAgain() throws {
        #expect(try waiting(.connecting(.reaching), items: nil) == "Connecting…")
        #expect(try waiting(.connecting(.reaching), items: []) == "Reconnecting…")
    }

    @Test func connectedMachineWaitsForNothing() throws {
        #expect(try waiting(.connected, items: []) == nil)
    }

    /// One the engine tries again by itself goes on being connected to between two tries.
    @Test func troubleThatIsTriedAgainKeepsTheSpinner() throws {
        #expect(try waiting(.troubled(Trouble(.noAnswer)), items: nil) == "Connecting…")
        #expect(try waiting(.troubled(Trouble(.noAnswer)), items: []) == "Reconnecting…")
    }

    @Test func troubleOnlyThePersonCanMendHasNone() throws {
        #expect(try waiting(.troubled(Trouble(.loginRefused)), items: []) == nil)
        #expect(try waiting(.troubled(Trouble(.hostKeyUnknown)), items: nil) == nil)
    }
}
