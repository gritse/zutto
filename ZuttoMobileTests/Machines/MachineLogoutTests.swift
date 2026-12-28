//
//  MachineLogoutTests.swift
//  ZuttoMobileTests
//

import Foundation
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
            PreviewMachine("Again", standing: .connecting(.reaching), endsAtLogout: true),
        ])

        #expect(store.machines.map(\.warnsOfLogout) == [true, false, false, true])
    }

    /// It said that what runs there is not touched, also where letting go of it may end that.
    @Test(arguments: [false, true])
    func removingAMachineSaysWhatMayEnd(hasUnsentMessage: Bool) {
        let keeps = String(localized: ClosingText.ofMachine(hasUnsentMessage: hasUnsentMessage, endsAtLogout: false))
        let ends = String(localized: ClosingText.ofMachine(hasUnsentMessage: hasUnsentMessage, endsAtLogout: true))

        #expect(keeps.contains("is not touched") && !keeps.contains("may end"))
        #expect(ends.contains("may end") && !ends.contains("is not touched"))
        #expect([keeps, ends].allSatisfy { $0.contains("did not send") == hasUnsentMessage })
    }
}
