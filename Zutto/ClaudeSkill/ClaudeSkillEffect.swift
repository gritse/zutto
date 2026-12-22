//
//  ClaudeSkillEffect.swift
//  Zutto
//

/// Side effects of configuring Zutto through Claude Code.
nonisolated enum ClaudeSkillEffect: Equatable, Sendable {
    /// At launch: bring an unedited skill up to date, and find out whether the offer
    /// is due.
    case checkAtLaunch

    /// Remember that the offer was shown, so that it is not shown again by itself.
    case rememberOffer

    /// For the menu command: whether `claude` is found and the skill is there.
    case check

    /// Write the skill (an edited one is kept).
    case install

    /// Make the config folder and the default config where there is none, as "Edit Config File…"
    /// does, and the line for the tab.
    case prepareTab
}
