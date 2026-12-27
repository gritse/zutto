//
//  ZuttoStoreTabsTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What the menu of an open tab does: a tab beside it, and when closing it asks first.
@MainActor
struct ZuttoStoreTabsTests {
    private let store = ZuttoStore.preview([PreviewMachine("Studio", items: [
        .workspace("Shop", tabs: [
            PreviewTab("zsh", directory: "/home/kim/shop"),
            PreviewTab("make", running: .program("make")),
        ]),
        .workspace("Notes", tabs: [PreviewTab("zsh", running: .prompt)]),
    ])])

    @Test func newTabIsTheLastOfItsWorkspaceAndStartsInTheSameFolder() throws {
        let shop = try store.workspace(called: "Shop")

        let new = try #require(store.newTab(beside: shop.tabs[0]))

        #expect(shop.tabs.count == 3)
        #expect(shop.tabs.last?.id == new)
        #expect(shop.tabs.last?.directory == "/home/kim/shop")
    }

    @Test func tabWhoseShellWaitsClosesWithoutAQuestion() throws {
        let shop = try store.workspace(called: "Shop")

        let question = store.closeUnlessAsking(store.closingQuestion(for: shop.tabs[0].id))

        #expect(question == nil)
        #expect(shop.tabs.map(\.label) == ["make"])
    }

    @Test func tabWithAProgramAsksAndStaysMeanwhile() throws {
        let shop = try store.workspace(called: "Shop")

        let question = store.closeUnlessAsking(store.closingQuestion(for: shop.tabs[1].id))

        #expect(question?.tabs.map(\.label) == ["make"])
        #expect(shop.tabs.count == 2)
    }

    @Test func lastTabTakesItsWorkspaceAlong() throws {
        let notes = try store.workspace(called: "Notes")

        _ = store.closeUnlessAsking(store.closingQuestion(for: notes.tabs[0].id))

        #expect(store.topLevel == ["Shop"])
    }
}
