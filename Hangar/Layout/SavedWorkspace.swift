//
//  SavedWorkspace.swift
//  Hangar
//

/// A workspace as it is kept between launches. Its default title, "Workspace N", is not
/// saved: it is made from the number again.
nonisolated struct SavedWorkspace: Codable, Equatable, Sendable {
    var id: Workspace.ID

    /// The N in its default title. Left out when it is the id, which is also what files
    /// written before workspaces had numbers of their own mean.
    var number: Int?

    /// The name the person gave it, if they renamed it.
    var name: String?

    var tabs: [SavedTab] = []

    /// The number of the selected tab.
    var selectedTab: Int?

    /// How many tabs the workspace has created so far, so a number is never handed out twice.
    var createdTabCount = 0
}
