//
//  Workspace+TabLabels.swift
//  Zutto
//

// What a tab is called, the one way the strip, the window's title and the clipboard's
// sheet say it: its name, else its terminal's title, else its position among the
// strip's entries or the directory its shell is in. A pane of a split is called after
// its directory, as its entry's number is the whole tab's.

nonisolated extension Workspace {
    /// What a tab is called.
    func label(of id: WorkspaceTab.ID, isNumbered: Bool) -> String {
        tabs[id: id].map { $0.label ?? fallbackLabel(of: id, isNumbered: isNumbered) } ?? ""
    }

    /// What a tab is called while it has neither a name nor a title.
    func fallbackLabel(of id: WorkspaceTab.ID, isNumbered: Bool) -> String {
        guard let tab = tabs[id: id] else {
            return ""
        }

        let entries = entries
        let index = entries.firstIndex { $0.panes.contains(id) } ?? 0
        let isPane = entries.indices.contains(index) && entries[index].isSplit

        return tab.fallbackLabel(position: index + 1, isNumbered: isNumbered && !isPane, in: labelPlace)
    }

    /// Whether what a tab is called is neither a name nor a title, which can be a
    /// path, told apart by its end.
    func showsFallbackPath(of id: WorkspaceTab.ID) -> Bool {
        tabs[id: id].map { $0.label == nil && $0.showsPath(in: labelPlace) } ?? false
    }
}
