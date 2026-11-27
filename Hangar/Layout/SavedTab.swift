//
//  SavedTab.swift
//  Hangar
//

/// A tab as it is kept between launches. The title its terminal reported is not saved:
/// the tab comes back with a fresh shell, which reports its own.
nonisolated struct SavedTab: Codable, Equatable, Sendable {
    /// The tab's number inside its workspace, the second half of its id.
    var number: Int

    /// The name the person gave it, if they renamed it.
    var name: String?

    /// The directory its shell was in, where the tab's next shell starts.
    var directory: String?

    /// The id of the Claude Code session that was running in it, which the tab's next
    /// shell is asked to resume. Left out when none was.
    var claudeSession: String?

    /// The folder that Claude Code was told to keep its files in. Left out when it was
    /// told nothing, which is the usual case.
    var claudeConfigFolder: String?
}
