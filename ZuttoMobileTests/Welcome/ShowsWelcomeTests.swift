//
//  ShowsWelcomeTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// When the app shows its welcome.
@MainActor
struct ShowsWelcomeTests {
    @Test func appWithoutAMachineShowsIt() {
        #expect(ZuttoStore.preview(.firstLaunch).showsWelcome)
    }

    @Test func appWithMachinesDoesNot() {
        #expect(!ZuttoStore.preview().showsWelcome)
    }

    @Test func listThatCannotBeReadIsNoEmptyOne() {
        let store = ZuttoStore.preview(.unreadableList)

        #expect(!store.showsWelcome)

        store.startOver()

        #expect(store.showsWelcome)
    }
}
