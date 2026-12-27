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

        let isSaved = draft.save(over: old, of: shop.id, in: store)

        #expect(isSaved)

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

        let isSaved = draft.save(over: old, of: shop.id, in: store)

        #expect(isSaved)

        #expect(shop.name == "Store")
        #expect(shop.color == .red)
        #expect(shop.icon == "cart")
    }

    @Test func emptyNameGivesTheAutomaticOneBack() throws {
        let shop = try store.workspace(called: "Shop")
        let old = WorkspaceDraft(shop)
        var draft = old

        draft.name = ""

        let isSaved = draft.save(over: old, of: shop.id, in: store)

        #expect(isSaved)

        #expect(shop.name == nil)
        #expect(shop.label == "zsh")
    }

    /// The sheet stays open then, with what was changed in it.
    @Test func nothingIsAskedForWhileTheMachineIsNotConnected() async throws {
        let shop = try store.workspace(called: "Shop")
        let old = WorkspaceDraft(shop)
        var draft = old

        draft.name = "Store"
        store.director?.set(.troubled(Trouble(.noAnswer)), of: store.machines[0].id)
        await store.director?.settle()

        #expect(!draft.save(over: old, of: shop.id, in: store))
        #expect(shop.name == "Shop")
        #expect(store.failedChanges == nil)
    }
}
