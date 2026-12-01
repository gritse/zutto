//
//  SearchMatches.swift
//  Hangar
//

/// Where the current match of a search is among all its matches.
nonisolated struct SearchMatches: Equatable, Sendable {
    /// The place of the current match, counted from 1. Zero when no match is current.
    var index: Int

    /// How many matches there are.
    var total: Int
}
