//
//  ClaudeImportEffect.swift
//  Hangar
//

/// Side effects of the import of Claude Code sessions.
nonisolated enum ClaudeImportEffect: Equatable, Sendable {
    /// Ask Claude Code which sessions run, for the sheet that is open.
    case list

    /// Ask the same on the first launch, to find out whether to open the sheet at all.
    case listForFirstLaunch
}
