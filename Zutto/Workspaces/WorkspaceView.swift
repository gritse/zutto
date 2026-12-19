//
//  WorkspaceView.swift
//  Zutto
//

import SwiftUI

/// The content of one workspace: its tab strip, and below it the panes of the focused
/// tab's entry, a tab alone or a split's (`PaneAreaView`), each with its find bar while a
/// search is open in it, and its terminal or a note in its place.
struct WorkspaceView: View {
    let workspace: Workspace

    /// The panes on screen, or `nil` without a focused tab.
    var panes: ShownPanes?

    /// What is said over the whole pane area, in place of every pane, or `nil`.
    var note: WorkspaceNote?

    /// The terminal of a pane, while its session runs.
    let terminal: (WorkspaceTab.ID) -> (any TabTerminal)?

    let config: Config

    /// The workspace's tabs as the tab strip shows them. Without any, and while the
    /// settings hide the strip, there is none: the panes start right below the title
    /// bar.
    var tabStrip: [TabStripEntry]?

    /// What the strip's Merge with ▸ calls each entry.
    var mergeTargets: [TabStripMergeTarget] = []

    /// The text in a pane's find bar, where the store keeps it.
    let searchText: (WorkspaceTab.ID) -> Binding<String>

    let send: (TabsAction) -> Void

    /// Called with each ratio a divider's drag asks for, and once it ends.
    var resize: (SplitDividerPlace, Double) -> Void = { _, _ in }
    var resizeEnded: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            if let tabStrip {
                TabStrip(entries: tabStrip, selection: workspace.selectedEntry, mergeTargets: mergeTargets, send: send)
            }

            if let note {
                WorkspaceNoteView(note: note, config: config)
            } else if workspace.tabs.isEmpty {
                ContentUnavailableView {
                    Label("No Tabs", systemImage: "rectangle.dashed")
                } actions: {
                    Button("New Tab") {
                        send(.newTab)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let panes {
                PaneAreaView(panes: panes, terminal: terminal, config: config, searchText: searchText, send: send, resize: resize, resizeEnded: resizeEnded)
            }
        }
        // Up into the room of the title bar, which shows it when it is see-through. It takes
        // no clicks: SwiftUI tells AppKit that a press on a background that does must not
        // move the window, and the title above it could then not be dragged.
        .background {
            Color(nsColor: config.workspaceBackground)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .navigationTitle(
            workspace.windowTitle(
                config.windowTitle,
                numbersTabs: config.numbersTabs,
                workspaceTitle: config.workspaceTitle
            )
        )
    }
}

#Preview("With tabs") {
    let workspace = Workspace.sample(tabs: [1, 2], selected: 2)

    WorkspaceView(
        workspace: workspace,
        panes: WorkspacesState(workspaces: [workspace], selection: 1).shownPanes,
        terminal: { _ in nil },
        config: Config(),
        tabStrip: workspace.tabStripEntries(),
        searchText: { _ in .constant("") },
        send: { _ in }
    )
    .frame(width: 500, height: 300)
}

#Preview("A split") {
    let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2, splits: [[1, 2]])

    WorkspaceView(
        workspace: workspace,
        panes: WorkspacesState(workspaces: [workspace], selection: 1).shownPanes,
        terminal: { _ in nil },
        config: Config(),
        tabStrip: workspace.tabStripEntries(),
        searchText: { _ in .constant("") },
        send: { _ in }
    )
    .frame(width: 600, height: 300)
}

#Preview("Empty") {
    WorkspaceView(workspace: .sample(), terminal: { _ in nil }, config: Config(), tabStrip: [], searchText: { _ in .constant("") }, send: { _ in })
        .frame(width: 500, height: 300)
}
