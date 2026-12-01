//
//  LayoutEffect.swift
//  Hangar
//

/// Side effects of keeping the layout between launches.
nonisolated enum LayoutEffect: Equatable, Sendable {
    /// Read the layout saved by the last launch. The answer comes back as `loaded`,
    /// `loadFailed` or `leftAlone`.
    case load

    /// The layout changed: save it a moment from now, together with whatever changes
    /// until then. The save comes back as `saveDue`.
    case scheduleSave

    /// Drop the save that is waiting, because the layout is being saved right now.
    case cancelSave

    /// Find out which directory the shell of each of these tabs is in, before the layout
    /// is saved. The answer comes back as `directoriesChecked`.
    case checkDirectories([WorkspaceTab.ID])

    /// Save the layout, replacing what was saved before. The answer comes back as
    /// `saved` or `saveFailed`.
    case save(SavedLayout)
}
