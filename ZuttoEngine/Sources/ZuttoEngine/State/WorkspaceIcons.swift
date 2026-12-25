//
//  WorkspaceIcons.swift
//  ZuttoEngine
//

/// The SF Symbols a workspace's icon is chosen from on a Mac, by their names, in the
/// order the Mac's picker shows them. A name that is not among them is no icon, as
/// on the Mac, whose sidebar shows its default icon for a symbol only a later Zutto
/// has: so `Workspace.icon` says what the Mac shows, and goes on meaning that.
///
/// The Mac app has the same list (`WorkspaceIconChoice`). A test on each side holds
/// its list to one file, `Listing/icons.txt` in the engine's tests: a symbol added on
/// one side fails the other's test until it is added there too.
nonisolated enum WorkspaceIcons {
    static let names = [
        "terminal", "apple.terminal", "chevron.left.forwardslash.chevron.right", "curlybraces", "swift",
        "hammer", "wrench.and.screwdriver", "ladybug", "ant", "testtube.2", "cpu", "server.rack",
        "externaldrive", "network", "cloud", "shippingbox", "cube", "gearshape",

        "house", "building.2", "briefcase", "book", "doc.text", "graduationcap", "globe", "cart",

        "star", "heart", "bolt", "flame", "leaf", "sparkles", "flag", "tag", "bell", "lock", "brain",
        "gamecontroller", "paintbrush", "music.note",
    ]

    private static let known = Set(names)

    /// The name, when it is one of the list's; `nil` for none and for any other.
    static func known(_ name: String?) -> String? {
        name.flatMap { known.contains($0) ? $0 : nil }
    }
}
