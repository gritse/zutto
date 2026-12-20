//
//  FolderAction.swift
//  Zutto
//

/// What the person does to one folder, on its row in the sidebar.
nonisolated enum FolderAction: Equatable, Sendable {
    /// The person collapsed the folder to its row, or expanded it again, with a click
    /// anywhere on the row. The keyboard goes back to the terminal in front.
    case setExpanded(Bool)
}
