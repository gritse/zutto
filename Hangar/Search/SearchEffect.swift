//
//  SearchEffect.swift
//  Hangar
//

/// Side effects the search of one tab asks for. They are carried out in that tab's terminal.
nonisolated enum SearchEffect: Equatable, Sendable {
    /// Search the terminal for the text and go to a match: select it and scroll it
    /// into view. The answer comes back as `matched`.
    case find(text: String, isCaseSensitive: Bool, SearchDirection)

    /// Forget the search in the terminal and take the selection off its match.
    case clear

    /// Find out what is selected in the terminal, to search for it. The answer comes
    /// back as `selectionRead`.
    case readSelection
}
