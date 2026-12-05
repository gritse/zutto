//
//  SavedLayout.swift
//  Hangar
//

/// What is kept between launches: the workspaces and their tabs, without anything that
/// belongs to a running shell. It is a type of its own, so the file format does not
/// change every time the state does.
///
/// The file is written as the oldest format that can hold it. A layout with a
/// workspace on another machine is version 2: a Hangar from before there were such
/// workspaces leaves a file of a newer version alone, and so cannot bring one back as
/// a workspace on this Mac, with its sessions left on the machine and nobody to find
/// them. Every other layout is version 1, which that Hangar reads as before.
nonisolated struct SavedLayout: Codable, Equatable, Sendable {
    /// The newest file format this version of the app reads.
    static let currentVersion = 2

    /// The format of a layout whose workspaces are all on this Mac.
    static let versionWithoutMachines = 1

    var version = SavedLayout.versionWithoutMachines

    var workspaces: [SavedWorkspace] = []

    var selection: Workspace.ID?

    /// Whether the sidebar is hidden. Left out while it shows, which is the usual case.
    var isSidebarHidden: Bool?

    /// Whether this Mac's group in the sidebar is collapsed. Left out while it shows
    /// its workspaces, which is also what a file written before a group could be
    /// collapsed means.
    var isThisMacCollapsed: Bool?

    /// The machines whose groups in the sidebar are collapsed, by name and in
    /// alphabetical order. Left out while there is none.
    var collapsedMachines: [String]?

    /// How many workspaces have been created so far, so a number is never handed out twice.
    var createdCount = 0
}
