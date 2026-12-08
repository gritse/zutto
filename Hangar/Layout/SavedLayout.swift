//
//  SavedLayout.swift
//  Hangar
//

/// What is kept between launches: the workspaces and their tabs, without anything that
/// belongs to a running shell. It is a type of its own, so the file format does not
/// change every time the state does.
///
/// The file is written as the oldest format that can hold it. A layout that keeps how
/// the window showed a machine's catalog is version 3 (0.6): a Hangar from before the
/// catalog leaves it alone, and so does not bring back this Mac's workspaces of the
/// old view without the catalog's beside them as if they were all. A layout with a
/// workspace on another machine is version 2: a Hangar from before there were such
/// workspaces leaves a file of a newer version alone, and so cannot bring one back as
/// a workspace on this Mac, with its sessions left on the machine and nobody to find
/// them. Every other layout is version 1, which that Hangar reads as before.
///
/// This Mac's workspaces in it are those of the old view, whose tabs run in shells
/// of the app's. One of an older version's with a tab in a session is read without
/// that tab (`withoutThisMacsSessions`): this Mac's sessions are its catalog's now.
nonisolated struct SavedLayout: Codable, Equatable, Sendable {
    /// The newest file format this version of the app reads.
    static let currentVersion = 3

    /// The format of a layout that keeps a catalog's view, and may have workspaces on
    /// other machines.
    static let versionWithCatalogs = 3

    /// The format of a layout with a workspace on another machine.
    static let versionWithMachines = 2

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

    /// How the window showed each machine's catalog, by the catalog's ids. Left out
    /// while there is nothing to keep of one.
    var catalogs: [SavedCatalogView]?
}
