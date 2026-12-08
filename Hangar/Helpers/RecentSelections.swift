//
//  RecentSelections.swift
//  Hangar
//

/// What a list had selected, the most recent first: the one selected now, then the one
/// before it, and so on, each once and at most `limit`. When the selected element goes,
/// the selection returns to the one before it that is still there
/// (`Array.remove(id:selection:recent:)`).
///
/// Any two compare equal, so that a value that holds one is compared by its other
/// properties alone. That is sound only while the list changes with something that is
/// compared: whoever keeps one notes the selection in it right after the selection
/// changed, and renames or forgets an element only when the elements themselves
/// changed. A change to it alone is then never one a comparison would miss.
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
        // What is noted most often: the selection did not change, and nothing went.
        if selected == nil || ids.first == selected, ids.allSatisfy(isKept) {
            return false
        }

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
    ///
    /// - Returns: Whether it had the old id.
    @discardableResult
    mutating func rename(_ old: ID, to new: ID) -> Bool {
        guard old != new, ids.contains(old) else {
            return false
        }

        ids = ids.filter { $0 != new }.map { $0 == old ? new : $0 }

        return true
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        true
    }
}
