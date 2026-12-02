//
//  TerminalSession+Search.swift
//  Hangar
//

import SwiftTerm

// Searching the terminal's screen and scrollback. SwiftTerm finds the matches, selects
// the one it goes to and scrolls it into view; other matches are not marked.

extension TerminalSession {
    /// How many matches are counted at most. SwiftTerm counts a thousand unless told
    /// otherwise, from the top, and a search that starts at the newest match would then
    /// have no place among them in a long scrollback.
    private static let matchLimit = 100_000

    /// Searches for `text` and goes to a match.
    ///
    /// - Returns: Where that match is among all matches. No match is zero of zero.
    ///   A tab without a terminal view has nothing to search: SwiftTerm searches in
    ///   the view.
    func search(for text: String, isCaseSensitive: Bool, _ direction: SearchDirection) -> SearchMatches {
        guard let terminal else {
            return SearchMatches(index: 0, total: 0)
        }

        let options = SearchOptions(caseSensitive: isCaseSensitive)

        switch direction {
        case .latest:
            // Starting over, and backwards from the end, finds the newest match first.
            terminal.clearSearch()
            terminal.findPrevious(text, options: options)

        case .next:
            terminal.findNext(text, options: options)

        case .previous:
            terminal.findPrevious(text, options: options)
        }

        let summary = terminal.searchMatchSummary(text, options: options, limit: Self.matchLimit)

        return SearchMatches(index: summary.index, total: summary.total)
    }

    /// Forgets the search and takes the selection off its match.
    func clearSearch() {
        terminal?.clearSearch()
    }

    /// The text that is selected in the terminal, or `nil` when nothing is.
    var selectedText: String? {
        terminal?.getSelection()
    }
}
