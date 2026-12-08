//
//  RecentSelections.swift
//  Hangar
//

/// What a list had selected, the most recent first: the one selected now, then the one
/// before it, and so on, each once. When the selected element goes, the selection
/// returns to the one before it that is still there (`Array.remove(id:selection:recent:)`).
///
/// It is the window's own bookkeeping, which nothing shows and the layout does not
/// keep: any two are equal, so that a state is compared by what it shows, and a change
/// to this alone draws nothing again and saves no layout.
nonisolated struct RecentSelections<ID: Hashable & Sendable>: Equatable, Sendable {
    /// How many it keeps at most. Older ones are forgotten.
    static var limit: Int {
        32
    }

    private(set) var ids: [ID] = []

    /// Puts `selected` in front, and forgets what `isKept` says is gone.
    ///
    /// - Returns: Whether anything changed.
    @discardableResult
    mutating func note(_ selected: ID?, isKept: (ID) -> Bool) -> Bool {
        var noted: [ID] = []

        if let selected {
            noted.append(selected)
        }

        for id in ids where id != selected && isKept(id) {
            noted.append(id)
        }

        noted = Array(noted.prefix(Self.limit))

        guard noted != ids else {
            return false
        }

        ids = noted

        return true
    }

    /// Follows an element that is known under a new id now, in its place.
    mutating func rename(_ old: ID, to new: ID) {
        guard ids.contains(old) else {
            return
        }

        ids = ids.filter { $0 != new }.map { $0 == old ? new : $0 }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        true
    }
}
