//
//  WorkspaceRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A workspace, with the icon it has on the Mac. A tap opens its tab, or
/// a menu of its tabs where it has several; while workspaces are selected the row is
/// only ticked.
struct WorkspaceRow: View {
    @Environment(\.editMode) private var editMode

    let workspace: Workspace
    let openTab: (WorkspaceTab.ID) -> Void

    var body: some View {
        ZStack {
            if editMode?.wrappedValue.isEditing == true || workspace.tabs.isEmpty {
                label
            } else if workspace.tabs.count == 1 {
                Button { openTab(workspace.tabs[0].id) } label: { label }
            } else {
                Menu {
                    ForEach(workspace.tabs) { tab in
                        TabMenuItem(tab: tab) { openTab(tab.id) }
                    }
                } label: {
                    label
                }
            }
        }
        .buttonStyle(.plain)
        .modifier(WorkspaceActions(workspace: workspace))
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
