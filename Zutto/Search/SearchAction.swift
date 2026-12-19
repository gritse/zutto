//
//  SearchAction.swift
//  Zutto
//

/// Everything that can happen to the search of one tab.
nonisolated enum SearchAction: Equatable, Sendable {
    /// Opens the tab's find bar, or gives it the keyboard again when it is open already.
    case start

    /// Closes the find bar and clears the match. The tabs reducer then gives the
    /// keyboard back to the tab's terminal.
    case end

    /// The person changed the text in the find bar. The terminal is searched as they type.
    case textChanged(String)

    /// Goes to the next or the previous match. Without a search text it does nothing.
    case navigate(SearchDirection)

    /// Searches for the text that is selected in the tab's terminal, which is asked for first.
    case useSelection

    /// The answer to "what is selected in the terminal?". With a selection, it becomes
    /// the search text, and the find bar opens if it was closed. Without one, nothing
    /// happens.
    case selectionRead(String?)

    /// The terminal searched for `text` and says where the match it went to is among
    /// all matches.
    case matched(text: String, SearchMatches)

    /// The find bar's field took the keyboard, by a click: in a split its pane is
    /// focused, and the keyboard stays in the field.
    case tookKeyboard
}
