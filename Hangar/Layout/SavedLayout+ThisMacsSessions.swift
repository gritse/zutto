//
//  SavedLayout+ThisMacsSessions.swift
//  Hangar
//

nonisolated extension SavedLayout {
    /// The layout without the tabs of this Mac that ran in sessions, which a version
    /// before the catalog started (0.6): this Mac's sessions are its catalog's now,
    /// and the catalog takes none of those over. A workspace of this Mac left without
    /// a tab goes with them; one of the old view, and every workspace of another
    /// machine, stays as it is. A selection of a workspace that went, or of a tab
    /// that went, moves on when the layout is brought back.
    ///
    /// - Returns: The layout, and whether anything went.
    func withoutThisMacsSessions() -> (layout: SavedLayout, droppedAny: Bool) {
        var layout = self
        var droppedAny = false

        layout.workspaces = workspaces.compactMap { workspace in
            guard workspace.machine == nil else {
                return workspace
            }

            var kept = workspace

            kept.tabs = workspace.tabs.filter { $0.session == nil }

            guard kept.tabs.count < workspace.tabs.count else {
                return workspace
            }

            droppedAny = true

            return kept.tabs.isEmpty ? nil : kept
        }

        return (layout, droppedAny)
    }
}
