//
//  ClaudeImportEffect.swift
//  Hangar
//

/// Side effects of the import of Claude Code sessions.
nonisolated enum ClaudeImportEffect: Equatable, Sendable {
    /// Ask Claude Code which sessions run, and find out which processes run in these
    /// tabs, the window's own, so that what is in Hangar already can be told apart. The
    /// answer comes back as `listed`, or as `listFailed`. A question that is still on
    /// its way is ended first.
    case list(ownTabs: [WorkspaceTab.ID])

    /// End the question that is on its way: nobody waits for its answer any more.
    case cancelListing

    /// Say `offerExpired` after this wait: the first launch offers the import only
    /// soon after it, once this Mac's agent answers.
    case expireOffer(after: Duration)
}
