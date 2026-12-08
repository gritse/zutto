//
//  CatalogEditing.swift
//  Hangar
//

import Foundation
import HangarRelay

/// How the window words a change it asks of a catalog's agent: the `move`s that put
/// things where the person dropped them, and a name the agent takes.
nonisolated enum CatalogEditing {
    /// The `move`s that put ids before an anchor, or at the end with `nil`, keeping
    /// the order they have, as `Array.move(ids:before:)` does: each is taken out and
    /// put before the anchor, at its place once the ones before it moved. An anchor
    /// that moves itself is the end. None when the order would end as it began.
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
