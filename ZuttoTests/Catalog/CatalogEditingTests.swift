//
//  CatalogEditingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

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

    /// An id that is not in the order is left out of the moves: the sessions and the
    /// splits move only what is among them.
    @Test func movesLeaveOutAnIdThatIsNotInTheOrder() {
        let moves = CatalogEditing.moves(of: ["x", "c"], before: "a", in: ["a", "b", "c", "d"])

        #expect(moves.map(\.id) == ["c"])
        #expect(moves.map(\.index) == [0])
    }

    /// What comes from elsewhere is put into the order: the members first, in the
    /// order's order, then the newcomers in the order given, each at its index once
    /// the ones before it moved. An anchor that moves itself is the end.
    @Test(arguments: [
        (["x"], "c" as String?, [Placement("x", 2, true)]),
        (["x"], nil, [Placement("x", 4, true)]),
        (["x", "b"], "d", [Placement("b", 2, false), Placement("x", 3, true)]),
        (["x", "y"], "a", [Placement("x", 0, true), Placement("y", 1, true)]),
        (["x", "c"], "c", [Placement("c", 3, false), Placement("x", 4, true)]),
        (["x", "x"], nil, [Placement("x", 4, true)]),
    ] as [([String], String?, [Placement])])
    func placementsPutNewcomersIntoTheOrder(_ moving: [String], _ anchor: String?, _ expected: [Placement]) {
        let placements = CatalogEditing.placements(of: moving, before: anchor, among: ["a", "b", "c", "d"])

        #expect(placements.map { Placement($0.id, $0.index, $0.isNew) } == expected)
    }

    /// Members alone are placed as `moves` places them, and nothing is placed when the
    /// order ends as it began.
    @Test(arguments: [
        (["b"], "a" as String?),
        (["a", "c"], "b"),
        (["c"], "d"),
        (["c", "d"], nil),
    ] as [([String], String?)])
    func placementsOfMembersAreTheMoves(_ moving: [String], _ anchor: String?) {
        let order = ["a", "b", "c", "d"]
        let placements = CatalogEditing.placements(of: moving, before: anchor, among: order)
        let moves = CatalogEditing.moves(of: moving, before: anchor, in: order)

        #expect(placements.map { Placement($0.id, $0.index, $0.isNew) } == moves.map { Placement($0.id, $0.index, false) })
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

    struct Placement: Equatable, CustomStringConvertible {
        let id: String
        let index: Int
        let isNew: Bool

        init(_ id: String, _ index: Int, _ isNew: Bool) {
            self.id = id
            self.index = index
            self.isNew = isNew
        }

        var description: String {
            "\(id)@\(index)\(isNew ? " new" : "")"
        }
    }
}
