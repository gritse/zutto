//
//  ClaudeImportEffect.swift
//  Hangar
//

/// Side effects of the import of Claude Code sessions.
nonisolated enum ClaudeImportEffect: Equatable, Sendable {
    /// Ask Claude Code which sessions run. The answer comes back as `listed`, or as
    /// `listFailed`. A question that is still on its way is ended first.
    case list

    /// End the question that is on its way: nobody waits for its answer any more.
    case cancelListing
}
