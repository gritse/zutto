//
//  SearchDirection.swift
//  Hangar
//

/// Which match a search goes to.
nonisolated enum SearchDirection: Equatable, Sendable {
    /// The match nearest the end of the buffer, where the newest output is: where a
    /// search starts when its text changes.
    case latest

    /// The match after the current one, starting over at the top after the last.
    case next

    /// The match before the current one, starting over at the bottom after the first.
    case previous
}
