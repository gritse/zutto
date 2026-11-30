//
//  WorkspaceIconKind.swift
//  Hangar
//

/// What a workspace's icon is drawn with.
nonisolated enum WorkspaceIconKind: Equatable, Sendable {
    /// An SF Symbol: the terminal, or the one the person chose.
    case symbol(String)

    /// The Claude logo, which keeps its own colours.
    case claudeLogo
}
