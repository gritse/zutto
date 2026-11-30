//
//  WorkspaceColor.swift
//  Hangar
//

/// A colour the person can give a workspace's icon: the system colours, as Finder's tags
/// use them. A workspace without one has its icon in the sidebar's own colour.
nonisolated enum WorkspaceColor: String, CaseIterable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case pink
    case gray
}
