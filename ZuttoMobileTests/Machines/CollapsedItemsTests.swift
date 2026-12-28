//
//  CollapsedItemsTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoMobile

/// What is collapsed in the list, as it is kept for the next run.
struct CollapsedItemsTests {
    @Test func whatIsCollapsedIsThereInTheNextRun() {
        var items = CollapsedItems()

        #expect(items[isExpanded: "studio"])

        items[isExpanded: "studio"] = false
        items[isExpanded: "clients"] = false
        items[isExpanded: "clients"] = true

        let next = CollapsedItems(rawValue: items.rawValue)

        #expect(next == items)
        #expect(!next[isExpanded: "studio"])
        #expect(next[isExpanded: "clients"])
        #expect(CollapsedItems(rawValue: "") == CollapsedItems())
    }
}
