//
//  WorkspaceTab.swift
//  Hangar
//

/// One tab in a workspace's tab strip.
nonisolated struct WorkspaceTab: Identifiable, Equatable, Sendable {
    /// Unique across the window: the owning workspace plus a number that workspace never reuses.
    nonisolated struct ID: Hashable, Sendable {
        let workspace: Workspace.ID
        let number: Int
    }

    let id: ID

    /// The name the person gave it, if they renamed it.
    var name: String?

    /// The title its terminal reported. Nil until it reports one, and again once it
    /// clears it with an empty title.
    var title: String?

    /// The directory its shell was in when the app last asked. A tab that comes back
    /// on the next launch starts its shell there.
    var directory: String?

    /// The program that reports its status in the tab's terminal, under the name it
    /// gives itself, such as `claude-code`. Nil while no program reports one.
    var program: String?

    /// The name Claude Code reports itself under.
    private static let claudeCode = "claude-code"

    /// Whether Claude Code is running in the tab's terminal.
    var isRunningClaudeCode: Bool {
        program == Self.claudeCode
    }

    /// What the tab is called on screen: the person's name, or else its terminal's title.
    /// A tab with neither shows its position in the strip.
    var label: String? {
        name ?? title
    }
}
