//
//  SearchReducer.swift
//  Zutto
//

/// Applies an action to the search of one tab and returns the side effects it calls for.
/// The tabs reducer hands a tab's search actions on to it. A tab without a search has
/// no find bar: its search is `nil`.
///
/// What the find bar shows is state of the tab. The matching itself runs in the tab's
/// terminal as an effect, which reports back where the match it went to is among all.
nonisolated func searchReduce(search: inout TabSearch?, action: SearchAction) -> [SearchEffect] {
    switch action {
    case .start:
        guard search != nil else {
            search = TabSearch()

            return []
        }

        search?.focusRequests += 1

        return []

    case .end:
        guard search != nil else {
            return []
        }

        search = nil

        return [.clear]

    case .textChanged(let text):
        guard search != nil, search?.text != text else {
            return []
        }

        return find(text, in: &search)

    case .navigate(let direction):
        guard let search, search.canNavigate else {
            return []
        }

        return [.find(text: search.text, isCaseSensitive: search.isCaseSensitive, direction)]

    case .useSelection:
        return [.readSelection]

    // The tabs' reducer takes it: it is about which pane is focused.
    case .tookKeyboard:
        return []

    case .selectionRead(let selection):
        guard let selection, !selection.isEmpty else {
            return []
        }

        if search == nil {
            search = TabSearch()
        } else {
            search?.focusRequests += 1
        }

        return find(selection, in: &search)

    case .matched(let text, let matches):
        // An answer for a text the person has typed past, or for a bar that has closed.
        guard search?.text == text else {
            return []
        }

        search?.matches = matches

        return []
    }
}

/// Makes `text` the search text of a find bar that is open, and asks the terminal for
/// the match nearest the end. An empty text searches for nothing and clears the match.
private nonisolated func find(_ text: String, in search: inout TabSearch?) -> [SearchEffect] {
    search?.text = text
    search?.matches = nil

    guard !text.isEmpty, let search else {
        return [.clear]
    }

    return [.find(text: text, isCaseSensitive: search.isCaseSensitive, .latest)]
}
