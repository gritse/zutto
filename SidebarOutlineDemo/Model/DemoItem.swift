//
//  DemoItem.swift
//  SidebarOutlineDemo
//

import ZuttoClient

/// An item of the demo's sidebar, a stand-in for a machine's group, a folder or a
/// workspace of Zutto's. Its id is also its name unless it has another.
nonisolated struct DemoItem: Identifiable, Equatable, Sendable {
    nonisolated enum Kind: Sendable {
        case group
        case folder
        case workspace
    }

    let id: String
    var kind: Kind
    var name: String

    /// A workspace's symbol and its colour.
    var symbol = "terminal"
    var color: WorkspaceColor?

    /// The dot on its icon, and the count at the trailing edge.
    var signal: TabSignal?
    var count: Int?

    /// What a group's header shows beside its name.
    var isConnecting = false
    var hasWarning = false
}
