//
//  MachineLogoutTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// A machine that ends its tabs once this app is left said so only while it was not connected.
@MainActor
struct MachineLogoutTests {
    @Test func aConnectedMachineThatEndsItsTabsWarns() {
        let store = ZuttoStore.preview([
            PreviewMachine("Ends", endsAtLogout: true),
            PreviewMachine("Keeps"),
            PreviewMachine("Away", standing: .troubled(Trouble(.noAnswer)), endsAtLogout: true),
        ])

        #expect(store.machines.map(\.warnsOfLogout) == [true, false, false])
    }
}
