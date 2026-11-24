//
//  Workspace.swift
//  Hangar
//

/// One entry in a window's sidebar.
nonisolated struct Workspace: Identifiable, Equatable, Sendable {
    let id: Int

    var title: String
}
