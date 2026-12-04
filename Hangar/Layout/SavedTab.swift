//
//  SavedTab.swift
//  Hangar
//

/// A tab as it is kept between launches. The title its terminal reported is not saved:
/// a tab that comes back with a fresh shell is told a new one, and a tab that finds its
/// session again is told the title by that session.
nonisolated struct SavedTab: Codable, Equatable, Sendable {
    /// The tab's number inside its workspace, the second half of its id.
    var number: Int

    /// The name the person gave it, if they renamed it.
    var name: String?

    /// The directory its shell was in, where the tab's next shell starts.
    var directory: String?

    /// The Claude Code session that was running in it, which the tab's next shell is
    /// asked to resume. Left out when none was.
    var claude: SavedClaudeSession?

    /// The session the tab runs in, which outlives the app: the tab's next launch
    /// connects to it again, and gets a fresh shell only when it is gone. Left out
    /// for a tab whose terminal view runs its shell.
    var session: SavedSession?
}
