//
//  EditingItemTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// The rows of a place while the list is edited.
@MainActor
struct EditingItemTests {
    private let store = ZuttoStore.preview([PreviewMachine("Studio", items: [
        .workspace("Shop", tabs: [PreviewTab("zsh")]),
        .folder("Empty", []),
    ])])

    @Test func everyItemIsARowThatCanBeMoved() throws {
        let machine = try #require(store.machines.first)
        let items = try #require(machine.items)
        let rows = EditingItem.rows(of: items, at: .topLevel(of: machine.id))

        #expect(rows.map(\.id.item) == items.map(\.id))
    }

    /// The system takes a drop only beside a row. Before this one is the end of the place.
    @Test func placeWithNothingHasOneRowThatIsNoItem() throws {
        let place = ListPlace.folder(try store.folder(called: "Empty").id)
        let rows = EditingItem.rows(of: [], at: place)

        #expect(rows.map(\.id) == [.empty(place)])
        #expect(rows.first?.id.item == nil)
    }
}
