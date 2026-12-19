//
//  Workspace.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// One entry in a window's sidebar, holding its own strip of tabs.
nonisolated struct Workspace: Identifiable, Equatable, Sendable {
    let id: Int

    /// The N in its default title, "Workspace N". Unlike the id, a number is handed out
    /// again once no open workspace has it.
    var number: Int

    /// The name the person gave it, if they renamed it.
    var name: String?

    /// The icon the person gave it. Nil for the default: the terminal, or the Claude logo
    /// while Claude Code runs in it.
    var icon: WorkspaceIconChoice?

    /// The colour the person gave its icon. Nil for the sidebar's own colour.
    var color: WorkspaceColor?

    /// The machine the workspace's tabs run on, by its name in the person's list, or
    /// `nil` for this Mac. It is set when the workspace is made and never changes: a
    /// workspace is tied to one machine, and every tab in it is a session there.
    var machine: RemoteMachine.ID?

    /// The workspace in its machine's catalog that this one mirrors, or `nil` for a
    /// workspace the window keeps in its layout. Set when it is made, and never
    /// changed: a workspace with one is what the agent says it is, and every change
    /// to it, and to its tabs, is asked of the agent.
    var catalog: CatalogRef?

    /// Where the shells of its tabs are, as far as what a tab and the workspace are
    /// called goes.
    var labelPlace: TabLabelPlace {
        machine.map(TabLabelPlace.machine) ?? .thisMac
    }

    var tabs: [WorkspaceTab] = []

    /// The tabs of several panes, as its catalog has them (`CatalogSplit`), their
    /// panes named by the sessions of its tabs: only those whose sessions have tabs
    /// here, and each with two panes at least. Mirrored from the catalog and never
    /// changed in the window beside it (`WorkspacesState+CatalogMirror`). A workspace
    /// of no catalog has none.
    var splits: [CatalogSplit] = []

    /// A divider of one of its splits being dragged, laid over the split's layout
    /// until the drag ends and the agent is asked.
    var splitResize: SplitResize?

    /// The focused tab: in a split, the pane that has the keyboard.
    var selectedTab: WorkspaceTab.ID?

    /// The tabs it had selected, for the selection to return to when the selected one
    /// goes. Kept in step by `noteSelections(movedBy:)`.
    var recentTabs = RecentSelections<WorkspaceTab.ID>()

    /// How many tabs this workspace has created so far. New tab ids are numbered from it,
    /// and so are those of the tabs that are moved in from another workspace.
    var createdTabCount = 0

    /// What the workspace is called while it has no tabs and no name: "Workspace N".
    var title: String {
        String(localized: "Workspace \(number)")
    }

    /// What the workspace is called on screen: the person's name, or else its automatic name.
    func displayName(following source: WorkspaceTitle) -> String {
        name ?? automaticName(following: source)
    }

    /// What the workspace is called until the person names it. The name follows the
    /// workspace's first tab, so it changes when that tab's label or directory does, and
    /// when another tab is moved to the front. Two workspaces may end up with the same one.
    ///
    /// - Parameter source: Whether it is what the first tab shows in the tab strip, or
    ///   the name of the directory its shell is in. A tab shows its name, or else its
    ///   terminal's title, or else its directory: never its position, which says
    ///   nothing about the workspace.
    ///
    /// Without tabs it is "Workspace N". One of another machine's catalog follows its
    /// first tab as one on this Mac does, the directory as its agent says it
    /// (`TabLabelPlace`).
    func automaticName(following source: WorkspaceTitle) -> String {
        guard let first = tabs.first else {
            return title
        }

        switch source {
        case .tab: return first.label ?? first.directoryLabel(in: labelPlace)
        case .directory: return first.directoryName(in: labelPlace)
        }
    }

    /// The search that is open in the selected tab, with its find bar. Nil while that tab
    /// has none, and without a selected tab.
    var selectedSearch: TabSearch? {
        tabs.first { $0.id == selectedTab }?.search
    }

    /// Whether the selected tab is on the relay and has no terminal view now. The
    /// window shows a note in its place.
    var isSelectedTabDetached: Bool {
        tabs.first { $0.id == selectedTab }?.relay?.phase == .detached
    }

    /// Whether the selected tab waits for its machine to be reached again, its last
    /// screen dimmed (`TabRelayPhase.reconnecting`).
    var isSelectedTabReconnecting: Bool {
        tabs.first { $0.id == selectedTab }?.relay?.phase.isReconnecting == true
    }

    /// The selected tab, when it is a catalog's and another Zutto took its session:
    /// the window offers to take it back in place of its terminal. It is not taken
    /// back by itself, so that two Zuttos never take a tab from each other in turn;
    /// once no window shows the session, it waits as any tab that is not attached
    /// (`freeTakenTabs`).
    var selectedTabTakenByAnotherZutto: WorkspaceTab.ID? {
        guard catalog != nil, let tab = tabs.first(where: { $0.id == selectedTab }), tab.relay?.phase == .lost(.replaced) else {
            return nil
        }

        return tab.id
    }

    /// Whether "Close Other Tabs" on a tab would close anything: the workspace has
    /// another entry in its strip than the tab's.
    func canCloseTabs(otherThan tab: WorkspaceTab.ID) -> Bool {
        !tabs(otherThanEntryOf: tab).isEmpty
    }

    /// Whether "Close Tabs to the Right" on a tab would close anything: an entry comes
    /// after the tab's in the strip.
    func canCloseTabs(after tab: WorkspaceTab.ID) -> Bool {
        !tabs(afterEntryOf: tab).isEmpty
    }

    /// The tabs of the strip's other entries than the tab's, in the workspace's order.
    func tabs(otherThanEntryOf tab: WorkspaceTab.ID) -> [WorkspaceTab.ID] {
        guard let entry = entry(of: tab) else {
            return []
        }

        return tabs.map(\.id).filter { !entry.panes.contains($0) }
    }

    /// The tabs of the strip's entries after the tab's, in the workspace's order.
    func tabs(afterEntryOf tab: WorkspaceTab.ID) -> [WorkspaceTab.ID] {
        let entries = entries

        guard let index = entries.firstIndex(where: { $0.panes.contains(tab) }) else {
            return []
        }

        let after = Set(entries[(index + 1)...].flatMap(\.panes))

        return tabs.map(\.id).filter(after.contains)
    }

    /// Whether the commands that close the tabs around the selected one would close
    /// anything. Without a selected tab they would not.
    var canCloseOtherTabs: Bool { selectedTab.map(canCloseTabs(otherThan:)) ?? false }
    var canCloseTabsToTheRight: Bool { selectedTab.map(canCloseTabs(after:)) ?? false }

    /// Whether what the workspace is called is a directory with the path to it, which is
    /// told apart by its end: the person has not named the workspace, and its first tab
    /// has neither a name nor a terminal title to show.
    func isCalledAfterPath(following source: WorkspaceTitle) -> Bool {
        guard name == nil, source == .tab, let first = tabs.first else {
            return false
        }

        return first.label == nil && first.showsPath(in: labelPlace)
    }

    /// Whether Claude Code is running in one of the workspace's tabs.
    var isRunningClaudeCode: Bool {
        tabs.contains(where: \.isRunningClaudeCode)
    }

    /// What the workspace's icon is drawn with. An icon the person chose stays whatever
    /// runs in the workspace. With the default icon, the Claude logo takes the terminal's
    /// place while Claude Code runs in one of the tabs.
    var iconKind: WorkspaceIconKind {
        if let icon {
            return .symbol(icon.symbol)
        }

        return isRunningClaudeCode ? .claudeLogo : .symbol(WorkspaceIconChoice.defaultSymbol)
    }

    /// What the dot on the workspace's icon says: the most urgent signal among its tabs.
    /// Nil while none of them has one.
    var signal: TabSignal? {
        tabs.compactMap(\.signal).max()
    }

    /// How many of the workspace's tabs need the person. Nil when none does, so that the
    /// sidebar shows no count and not a zero.
    var needsInputCount: Int? {
        let count = tabs.count { $0.attention == .needsInput }

        return count > 0 ? count : nil
    }

    /// What the window is called while this workspace is selected.
    ///
    /// - Parameters:
    ///   - content: Whether the window is called after the workspace or after its selected
    ///     tab. Without a selected tab it is called after the workspace.
    ///   - numbersTabs: Whether a tab without a name or a terminal title shows its position
    ///     in the strip. Otherwise it shows the directory its shell is in.
    ///   - workspaceTitle: What the workspace is called while the person has not named it.
    func windowTitle(_ content: WindowTitle, numbersTabs: Bool, workspaceTitle: WorkspaceTitle) -> String {
        guard content == .tab, let index = tabs.firstIndex(where: { $0.id == selectedTab }) else {
            return displayName(following: workspaceTitle)
        }

        let tab = tabs[index]

        return tab.label ?? tab.fallbackLabel(position: index + 1, isNumbered: numbersTabs, in: labelPlace)
    }
}
