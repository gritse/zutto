//
//  WorkspaceColor.swift
//  Zutto
//

/// A colour the person can give a workspace's icon, by its name: the system colours.
/// How each looks is the app's to say, and so is the colour of an icon without one.
public nonisolated enum WorkspaceColor: String, CaseIterable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case pink
    case gray
}
