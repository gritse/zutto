//
//  WorkspaceColor.swift
//  ZuttoEngine
//

/// A colour the person gave a workspace's icon on a Mac: the system colours, as Finder's tags use them. Which colour
/// each is on screen is the screen's to say. A later Zutto may have more of them: a screen keeps a `default`, and a
/// colour this app does not know is none (`Workspace.color`).
public nonisolated enum WorkspaceColor: String, CaseIterable, Sendable {
    case red, orange, yellow, green, blue, purple, pink, gray
}
