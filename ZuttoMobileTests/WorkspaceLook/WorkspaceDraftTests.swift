//
//  WorkspaceDraftTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What saving a workspace's sheet changes.
@MainActor
struct WorkspaceDraftTests {
    private let store = ZuttoStore.preview([PreviewMachine("Studio", items: [
        .workspace("Shop", icon: "cart", color: .green, tabs: [PreviewTab("zsh")]),
    ])])

    @Test func everythingThatWasChangedIsSaved() throws {
        let shop = try store.workspace(called: "Shop")
        let old = WorkspaceDraft(shop)
        var draft = old

        draft.name = "Store"
        draft.icon = nil
        draft.color = .pink
        draft.save(over: old, of: shop.id, in: store)

        #expect(shop.name == "Store")
        #expect(shop.icon == nil)
        #expect(shop.color == .pink)
    }

    /// The sheet was open while the Mac chose another colour.
    @Test func whatWasNotChangedHereStaysAsAnotherZuttoHasItByNow() throws {
        let shop = try store.workspace(called: "Shop")
        let old = WorkspaceDraft(shop)
        var draft = old

        store.setColor(.red, of: shop.id)
        draft.name = "Store"
        draft.save(over: old, of: shop.id, in: store)

        #expect(shop.name == "Store")
        #expect(shop.color == .red)
        #expect(shop.icon == "cart")
    }

    @Test func emptyNameGivesTheAutomaticOneBack() throws {
        let shop = try store.workspace(called: "Shop")
        let old = WorkspaceDraft(shop)
        var draft = old

        draft.name = ""
        draft.save(over: old, of: shop.id, in: store)

        #expect(shop.name == nil)
        #expect(shop.label == "zsh")
    }
}
