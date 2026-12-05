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

    /// The SF Symbol the person chose as its icon. Left out for the default icon, which
    /// is also what a file written before workspaces had icons means.
    var icon: String?

    /// The colour the person gave its icon, by name. Left out for the sidebar's own colour.
    var color: String?

    /// The machine the workspace's tabs run on, by its name in the person's list.
    /// Left out for a workspace on this Mac. It is the name and never where the
    /// machine is reached: that is read from the list, where it is checked.
    var machine: String?

    var tabs: [SavedTab] = []

    /// The number of the selected tab.
    var selectedTab: Int?

    /// How many tabs the workspace has created so far, so a number is never handed out twice.
    var createdTabCount = 0
}
