//
//  WorkspaceSection.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A workspace as a section of a list: its tabs, which are dragged into another
/// order and into another workspace, under a header that names it and leads to its
/// page. Of the workspace's object it reads the tabs alone: the header and each row
/// are views of their own, which read the rest.
///
/// **A section holds nothing but the rows that are dragged, and a workspace is a
/// section's header, never a row.** The system reports where a row was dropped by
/// the collection it was dropped in and the row it stands before there. With a row
/// that is not dragged among the dragged ones, as a workspace's row above its tabs
/// was, a row dragged down into another workspace was reported one place off, or
/// in the workspace it came from, though the gap showed where it was let go; so it
/// was with such a row in a section of its own tabs. With a section for each
/// collection and nothing else in it, every drop was reported where its gap showed
/// (iOS 27.2). The collection's id is the workspace's, which is what the engine's
/// `move` takes.
struct WorkspaceSection: View {
    let workspace: Workspace

    /// The folders the workspace is in, from the top level down.
    let folders: [WorkspaceFolder]

    var body: some View {
        Section {
            ForEach(workspace.tabs) { tab in
                TabLink(tab: tab)
            }
            .reorderable(collectionID: workspace.id)
        } header: {
            WorkspaceHeader(workspace: workspace, folders: folders)
        }
    }
}
