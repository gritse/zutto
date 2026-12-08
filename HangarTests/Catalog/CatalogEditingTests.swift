//
//  CatalogEditingTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// How the window words what it asks of a catalog's agent: the moves, and a name.
struct CatalogEditingTests {
    /// The moves asked for put the ids where `Array.move(ids:before:)` puts them.
    @Test(arguments: [
        (["b"], "a" as String?),
        (["a"], nil),
        (["a", "b"], "d"),
        (["b", "a"], "c"),
        (["a", "c"], "b"),
        (["d", "a"], "a"),
        (["c"], "d"),
        (["e"], "a"),
    ] as [([String], String?)])
    func movesEndAsTheStripWould(_ moving: [String], _ anchor: String?) {
        let order = ["a", "b", "c", "d"]
        var expected = order.map(Letter.init)
        var asked = order

        expected.move(ids: moving, before: anchor)

        for move in CatalogEditing.moves(of: moving, before: anchor, in: order) {
            asked.removeAll { $0 == move.id }
            asked.insert(move.id, at: min(move.index, asked.count))
        }

        #expect(asked == expected.map(\.id))
    }

    /// Nothing is asked when the order ends as it began.
    @Test(arguments: [
        (["c"], "d" as String?),
        (["a", "b"], "c"),
        (["c", "d"], nil),
        (["e"], "a"),
    ] as [([String], String?)])
    func noMoveLeavesTheOrderAsItIs(_ moving: [String], _ anchor: String?) {
        #expect(CatalogEditing.moves(of: moving, before: anchor, in: ["a", "b", "c", "d"]).isEmpty)
    }

    @Test(arguments: [
        ("  Work ", "Work" as String?),
        (String(repeating: "a", count: 256), String(repeating: "a", count: 256)),
        (String(repeating: "a", count: 250) + " 🇵🇱", String(repeating: "a", count: 250)),
        (String(repeating: "a", count: 240) + "👩‍👩‍👧‍👦", String(repeating: "a", count: 240)),
        (String(repeating: "é", count: 129), String(repeating: "é", count: 128)),
        ("e" + String(repeating: "\u{301}", count: 200), nil),
        (" ", nil),
    ] as [(String, String?)])
    func aNameIsCutBetweenCharactersAndTrimmed(_ typed: String, _ name: String?) {
        #expect(CatalogEditing.name(typed) == name)
    }

    private struct Letter: Identifiable {
        let id: String
    }
}
