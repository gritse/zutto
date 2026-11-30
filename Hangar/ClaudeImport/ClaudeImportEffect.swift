//
//  ClaudeImportEffect.swift
//  Hangar
//

/// Side effects of the import of Claude Code sessions.
nonisolated enum ClaudeImportEffect: Equatable, Sendable {
    /// Ask Claude Code which sessions run. The answer comes back as `listed`, or as
    /// `listFailed`.
    case list
}
