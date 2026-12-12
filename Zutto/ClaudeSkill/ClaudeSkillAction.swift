//
//  ClaudeSkillAction.swift
//  Zutto
//

/// Everything that can happen to configuring Zutto through Claude Code.
nonisolated enum ClaudeSkillAction: Equatable, Sendable {
    /// The answer to the launch's look: whether the offer is due (not shown before,
    /// `claude` found, no skill there).
    case launchChecked(offerIsDue: Bool)

    /// The person chose Zutto ▸ Configure with Claude Code….
    case requested

    /// The answer to the menu command's look.
    case checked(claudeIsFound: Bool, skillIsInstalled: Bool)

    /// The person chose "Add Skill and Open Claude Code".
    case accepted

    /// The person chose "Not Now", or dismissed the offer.
    case declined

    /// The person chose "Open Tab Anyway" although `claude` was not found.
    case openedAnyway

    /// The person put away the word that `claude` was not found.
    case missingDismissed

    /// The skill is there now.
    case installed

    /// The config folder and its file are there, and the line for the tab is made.
    case tabReady(ClaudeSkillTab)

    /// The skill or the config could not be written.
    case failed(message: String)

    /// The person has read why, or that the tab could not be opened.
    case failureDismissed
}
