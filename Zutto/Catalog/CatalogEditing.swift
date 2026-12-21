//
//  CatalogEditing.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// How the window words a change it asks of a catalog's agent: the `move`s that put
/// things where the person dropped them, and a name the agent takes.
nonisolated enum CatalogEditing {
    /// The `move`s that put ids before an anchor, or at the end with `nil`, keeping
    /// the order they have, as `Array.move(ids:before:)` does: each is taken out and
    /// put before the anchor, at its place once the ones before it moved. An anchor
    /// that moves itself is the end. None when the order would end as it began.
    ///
    /// An id that is not in the order is left out: the sessions and the splits move
    /// only what is among the order they are asked in. What comes into the order from
    /// elsewhere is `placements(of:before:among:)`'s.
    static func moves(of moving: [String], before anchor: String?, in order: [String]) -> [(id: String, index: Int)] {
        let picked = Set(moving)
        let anchor = anchor.flatMap { picked.contains($0) ? nil : $0 }
        var moved = order
        var moves: [(id: String, index: Int)] = []

        for id in order where picked.contains(id) {
            moved.removeAll { $0 == id }

            let index = anchor.flatMap { moved.firstIndex(of: $0) } ?? moved.count

            moved.insert(id, at: index)
            moves.append((id, index))
        }

        return moved == order ? [] : moves
    }

    /// As `moves`, but an id that is not in the order comes into it: the members of the
    /// order go first, in the order's order, then the newcomers in the order given, each
    /// taken out when it is there and put before the anchor, or at the end with `nil`, at
    /// its place once the ones before it moved. An anchor that moves itself is the end.
    /// `isNew` says which came from elsewhere. None when the order would end as it began.
    static func placements(of moving: [String], before anchor: String?, among order: [String]) -> [(id: String, index: Int, isNew: Bool)] {
        let picked = Set(moving)
        let anchor = anchor.flatMap { picked.contains($0) ? nil : $0 }
        let members = order.filter(picked.contains)
        var seen = Set(order)
        let newcomers = moving.filter { seen.insert($0).inserted }
        var placed = order
        var placements: [(id: String, index: Int, isNew: Bool)] = []

        for id in members + newcomers {
            placed.removeAll { $0 == id }

            let index = anchor.flatMap { placed.firstIndex(of: $0) } ?? placed.count

            placed.insert(id, at: index)
            placements.append((id, index, !order.contains(id)))
        }

        return placed == order ? [] : placements
    }

    /// A name the person typed as the agent takes it: at most
    /// `CatalogLimits.textBytes` bytes, cut between characters, without the blanks
    /// around it. `nil` when nothing is left of it, which is not asked, as it would
    /// take the name away.
    static func name(_ typed: String) -> String? {
        var bytes = 0
        var kept = ""

        for character in typed {
            bytes += character.utf8.count

            guard bytes <= CatalogLimits.textBytes else {
                break
            }

            kept.append(character)
        }

        let name = kept.trimmingCharacters(in: .whitespacesAndNewlines)

        return name.isEmpty ? nil : name
    }
}
