//
//  SavedCatalogView.swift
//  Zutto
//

/// How the window showed one machine's catalog (0.6), as it is kept between launches:
/// what the person chose among its workspaces and tabs, by the catalog's ids. The
/// workspaces and tabs themselves are not kept: they are the agent's, which the
/// window shows as it finds them at the next launch. An id the catalog no longer has
/// is passed over then.
nonisolated struct SavedCatalogView: Codable, Equatable, Sendable {
    /// The machine, by its name in the person's list. Left out for this Mac.
    var machine: String?

    /// The id of the catalog's workspace that was selected, when the window's
    /// selection was one of this catalog's.
    var selection: String?

    /// The selected tab of each workspace, its session's id, by the workspace's id.
    /// Left out while there is none.
    var selectedTabs: [String: String]?

    /// The pane each split tab had focused last, its session's id, so that a split tab
    /// chosen after a launch focuses that pane again. Left out while there is none.
    var activePanes: [String]?

    /// What the program in each tab had come to when the person had seen it, `done`
    /// or `failed` (`SavedSession.seen`), by its session's id. Left out while there
    /// is nothing they had seen.
    var seen: [String: String]?

    /// The folders the person collapsed (0.1.6), by the catalog's ids, sorted. Left out
    /// while there is none: an older Zutto skips the key, so the layout's version
    /// stays.
    var collapsedFolders: [String]?

    /// Whether it keeps nothing, and is left out of the layout.
    var isEmpty: Bool {
        selection == nil && selectedTabs == nil && activePanes == nil && seen == nil && collapsedFolders == nil
    }
}
