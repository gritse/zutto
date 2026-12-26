//
//  PreviewItem.swift
//  ZuttoEngine
//

/// A row of a made-up machine's list: a workspace with its tabs, or a folder with what is in it.
public nonisolated enum PreviewItem: Sendable {
    case folder(String, [PreviewItem])

    /// A workspace. With an empty name it is called after its first tab, as one the person never named.
    /// `icon` is an SF Symbol of those the Mac's picker has; any other shows none, as on the Mac.
    case workspace(String, icon: String? = nil, color: WorkspaceColor? = nil, tabs: [PreviewTab])
}
