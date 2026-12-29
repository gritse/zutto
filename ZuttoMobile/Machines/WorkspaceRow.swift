//
//  WorkspaceRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A workspace, with the icon it has on the Mac. A tap opens its tab, or
/// a menu of its tabs where it has several; while workspaces are selected the row is
/// only ticked. Touched and held, it has a menu of what can be done with it. The menu of
/// tabs opens for that too, so it has the same at its end.
struct WorkspaceRow: View {
    @Environment(\.editMode) private var editMode

    let workspace: Workspace
    let openTab: (WorkspaceTab.ID) -> Void

    @State private var prompts = WorkspacePrompts()

    var body: some View {
        ZStack {
            if editMode?.wrappedValue.isEditing == true {
                label
            } else if workspace.tabs.isEmpty {
                label
                    .contextMenu { menuItems }
            } else if workspace.tabs.count == 1 {
                Button { openTab(workspace.tabs[0].id) } label: { label }
                    .contextMenu { menuItems }
            } else {
                Menu { tabs } label: { label }
                    .background { menuToTheEdges }
            }
        }
        .buttonStyle(.plain)
        .modifier(WorkspaceActions(workspace: workspace, prompts: $prompts))
    }

    /// The same menu once more, unseen behind the row's, for a touch beside the text. A list hands a touch anywhere in a
    /// row to a button that is in it, and not to a menu, which takes one on its label alone. A larger label would not
    /// do: the menu opens where its label's edges are.
    private var menuToTheEdges: some View {
        Menu { tabs } label: {
            Color.clear
                .contentShape(.rect)
        }
        // Further than any row goes, in folders too, as only the system knows its room: the row cuts it off.
        .padding(.vertical, -40)
        .padding(.horizontal, -200)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var tabs: some View {
        Section {
            ForEach(workspace.tabs) { tab in
                TabMenuItem(tab: tab) { openTab(tab.id) }
            }
        }

        menuItems
    }

    private var menuItems: some View {
        WorkspaceMenuItems(workspace: workspace, prompts: $prompts)
    }

    private var label: some View {
        ListRowLabel(
            title: workspace.label,
            icon: ListRowIcon(of: workspace),
            signal: workspace.signal
        )
        .contentShape(.rect)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines[0].workspaces ?? []) { workspace in
        WorkspaceRow(workspace: workspace) { _ in }
    }
    .environment(store)
}
