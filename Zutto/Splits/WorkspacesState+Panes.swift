//
//  WorkspacesState+Panes.swift
//  Zutto
//

import CoreGraphics
import ZuttoRelay

// The panes on screen as the views take them, worked out in one place: where each is,
// laid out from its split with the divider being dragged laid over it, and what each
// shows, by its tab's phase.

nonisolated extension WorkspacesState {
    /// The panes the window shows, or `nil` without a focused tab.
    var shownPanes: ShownPanes? {
        guard let workspace = selectedWorkspace, let focused = workspace.selectedTab else {
            return nil
        }

        let full = CGRect(x: 0, y: 0, width: 1, height: 1)

        guard let split = workspace.split(of: focused), workspace.shownTabs.count > 1 else {
            return ShownPanes(panes: [pane(focused, in: full, of: workspace, isDimmed: false)], dividers: [])
        }

        var layout = split.layout

        if let resize = workspace.splitResize, resize.split == split.id {
            layout = layout.settingRatio(resize.ratio, at: resize.path)
        }

        let panes = layout.paneFrames().compactMap { frame in
            workspace.tab(ofSession: frame.session).map { pane($0, in: frame.rect, of: workspace, isDimmed: $0 != focused) }
        }

        return ShownPanes(panes: panes, dividers: layout.dividers(of: split.id))
    }

    private func pane(_ id: WorkspaceTab.ID, in frame: CGRect, of workspace: Workspace, isDimmed: Bool) -> ShownPane {
        let tab = workspace.tabs[id: id]

        return ShownPane(
            id: id,
            frame: frame,
            content: content(of: id, in: workspace),
            isFocused: id == workspace.selectedTab,
            isDimmed: isDimmed,
            search: tab?.search,
            imagePasteNote: imagePaste.notes[id]
        )
    }

    /// What a pane shows, by its tab's phase.
    private func content(of id: WorkspaceTab.ID, in workspace: Workspace) -> PaneContent {
        let phase = workspace.tabs[id: id]?.relay?.phase

        if let note = workspaceNote(for: id) {
            return note.isOverTheTerminal ? .reconnecting(note) : .note(note)
        }

        if phase == .detached {
            return .detached
        }

        if let ended = endedTab(for: id) {
            return .ended(ended)
        }

        if workspace.catalog != nil, phase == .lost(.replaced) {
            return .taken
        }

        return .terminal
    }
}
