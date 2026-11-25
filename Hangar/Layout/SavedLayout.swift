//
//  SavedLayout.swift
//  Hangar
//

/// What is kept between launches: the workspaces and their tabs, without anything that
/// belongs to a running shell. It is a type of its own, so the file format does not
/// change every time the state does.
nonisolated struct SavedLayout: Codable, Equatable, Sendable {
    /// The newest file format this version of the app reads and the one it writes.
    static let currentVersion = 1

    var version = SavedLayout.currentVersion

    var workspaces: [SavedWorkspace] = []

    var selection: Workspace.ID?

    /// Whether the sidebar is hidden. Left out while it shows, which is the usual case.
    var isSidebarHidden: Bool?

    /// How many workspaces have been created so far, so a number is never handed out twice.
    var createdCount = 0
}
