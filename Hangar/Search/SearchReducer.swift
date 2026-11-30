//
//  SearchReducer.swift
//  Hangar
//

/// Applies a search action to the tabs of one workspace and returns the side effects it
/// calls for. The tabs reducer hands the search actions on to it; any other action
/// changes nothing here.
///
/// What the find bar shows is state of the tab. The matching itself runs in the tab's
/// terminal as an effect, which reports back where the match it went to is among all.
nonisolated func searchReduce(workspace: inout Workspace, action: TabsAction) -> [TabsEffect] {
    switch action {
    case .startSearch:
        guard let index = selectedIndex(in: workspace) else {
            return []
        }

        guard workspace.tabs[index].search != nil else {
            workspace.tabs[index].search = TabSearch()

            return []
        }

        workspace.tabs[index].search?.focusRequests += 1

        return []

    case .endSearch:
        guard let index = selectedIndex(in: workspace), workspace.tabs[index].search != nil else {
            return []
        }

        let tab = workspace.tabs[index].id

        workspace.tabs[index].search = nil

        return [.clearSearch(tab), .focusTerminal(tab)]

    case .searchTextChanged(let id, let text):
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        guard workspace.tabs[index].search != nil, workspace.tabs[index].search?.text != text else {
            return []
        }

        return search(for: text, inTabAt: index, of: &workspace)

    case .navigateSearch(let direction):
        guard let index = selectedIndex(in: workspace), let search = workspace.tabs[index].search else {
            return []
        }

        guard !search.text.isEmpty else {
            return []
        }

        return [.search(workspace.tabs[index].id, text: search.text, isCaseSensitive: search.isCaseSensitive, direction)]

    case .searchSelection:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.readSelection(tab)]

    case .selectionRead(let id, let selection):
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        guard let selection, !selection.isEmpty else {
            return []
        }

        if workspace.tabs[index].search == nil {
            workspace.tabs[index].search = TabSearch()
        } else {
            workspace.tabs[index].search?.focusRequests += 1
        }

        return search(for: selection, inTabAt: index, of: &workspace)

    case .searchMatched(let id, let text, let matches):
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        // An answer for a text the person has typed past, or for a bar that has closed.
        guard workspace.tabs[index].search?.text == text else {
            return []
        }

        workspace.tabs[index].search?.matches = matches

        return []

    default:
        return []
    }
}

/// Where the selected tab sits in the workspace's tabs.
private nonisolated func selectedIndex(in workspace: Workspace) -> Int? {
    workspace.tabs.firstIndex { $0.id == workspace.selectedTab }
}

/// Makes `text` the search text of a tab whose find bar is open, and asks the terminal
/// for the match nearest the end. An empty text searches for nothing and clears the match.
private nonisolated func search(for text: String, inTabAt index: Int, of workspace: inout Workspace) -> [TabsEffect] {
    let tab = workspace.tabs[index].id

    workspace.tabs[index].search?.text = text
    workspace.tabs[index].search?.matches = nil

    guard !text.isEmpty, let search = workspace.tabs[index].search else {
        return [.clearSearch(tab)]
    }

    return [.search(tab, text: text, isCaseSensitive: search.isCaseSensitive, .latest)]
}
