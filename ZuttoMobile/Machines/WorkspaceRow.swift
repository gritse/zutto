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
                Menu {
                    Section {
                        ForEach(workspace.tabs) { tab in
                            TabMenuItem(tab: tab) { openTab(tab.id) }
                        }
                    }

                    menuItems
                } label: {
                    label
                }
            }
        }
        .buttonStyle(.plain)
        .modifier(WorkspaceActions(workspace: workspace, prompts: $prompts))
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
