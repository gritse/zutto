//
//  TabSearch.swift
//  Hangar
//

/// The search that is open in a tab: what the find bar above its terminal shows. A tab
/// without one has no find bar.
nonisolated struct TabSearch: Equatable, Sendable {
    /// The text that is searched for.
    var text = ""

    /// Where the current match is among all matches. Nil while nothing is searched for,
    /// and until the terminal has answered.
    var matches: SearchMatches?

    /// How many times the bar was asked to take the keyboard: once when it opens, and
    /// again each time the person asks for the search while it is open.
    var focusRequests = 1

    /// Whether there is anything to go to the next or the previous match of. Without a
    /// search text there is not.
    var canNavigate: Bool {
        !text.isEmpty
    }

    /// Whether upper and lower case are told apart. Search is smart-case: it ignores case
    /// unless the text has a capital letter.
    var isCaseSensitive: Bool {
        text.contains(where: \.isUppercase)
    }
}
