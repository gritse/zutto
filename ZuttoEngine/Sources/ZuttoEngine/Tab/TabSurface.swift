//
//  TabSurface.swift
//  ZuttoEngine
//

/// A surface that is in sight, and the tab it shows. Whoever makes surfaces numbers
/// them, each number once in a run.
nonisolated struct TabSurface: Equatable, Sendable {
    let id: Int
    var tab: WorkspaceTab.ID
}
