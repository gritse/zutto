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
    /// The note over the whole pane area, in place of every pane: a machine whose
    /// agent is not reached, while no pane on screen is connected or waits for its
    /// machine (which shows its last screen, dimmed, with Reconnect), and a workspace
    /// of it with no tabs. One note for all of them, not one in each pane.
    var areaNote: WorkspaceNote? {
        guard let workspace = selectedWorkspace, case .machine(let machine)? = host(of: workspace) else {
            return nil
        }

        let status = status(of: machine)

        guard status.isAgentUnreachable else {
            return nil
        }

        let showsItsOwn = shownTabs.contains { tab in
            guard let phase = workspace.tabs[id: tab]?.relay?.phase else {
                return false
            }

            return phase.isConnected || phase.isReconnecting
        }

        return showsItsOwn ? nil : .waiting(machine: machine.name, status)
    }

    /// The panes the window shows, or `nil` without a focused tab.
    var shownPanes: ShownPanes? {
        guard let workspace = selectedWorkspace, let focused = workspace.selectedTab else {
            return nil
        }

        let full = CGRect(x: 0, y: 0, width: 1, height: 1)

        guard let split = workspace.split(of: focused), workspace.shownTabs.count > 1 else {
            return ShownPanes(panes: [pane(focused, in: full, of: workspace, isDimmed: false)], dividers: [])
        }

        // Only the panes that have tabs, so that a pane the window closed leaves no
        // hole before the mirror catches up.
        var layout = split.layout.keeping { workspace.tab(ofSession: $0) != nil } ?? split.layout

        if let resize = splitResize, resize.split == split.id, resize.sessions == layout.sessions {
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
            isDimmed: isDimmed,
            search: tab?.search,
            imagePasteNote: imagePaste.notes[id],
            menu: paneMenu(for: id),
            followsPointer: config.focusFollowsMouse && isDimmed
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
