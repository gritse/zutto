//
//  WorkspaceMenuItems.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What can be done with a workspace, for the menu of its row. There is nothing while
/// its machine takes no changes, and a menu without items does not open.
struct WorkspaceMenuItems: View {
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace
    @Binding var prompts: WorkspacePrompts

    var body: some View {
        if workspace.takesChanges {
            Section {
                Button("Rename", systemImage: "pencil") { prompts.isRenaming = true }
                Button("Change Icon", systemImage: "square.grid.2x2") { prompts.isChoosingIcon = true }
                WorkspaceColorPicker(workspace: workspace.id)
            }

            Section {
                WorkspaceFolderMenu(workspace: workspace.id) { prompts.isNamingFolder = true }
            }

            Section {
                Button("Close", systemImage: "xmark", role: .destructive) { prompts.close(workspace, in: store) }
            }
        }
    }
}

#Preview {
    @Previewable @State var prompts = WorkspacePrompts()
    let store = ZuttoStore.preview()

    Menu("Workspace") {
        if let workspace = store.machines[0].workspaces?.first {
            WorkspaceMenuItems(workspace: workspace, prompts: $prompts)
        }
    }
    .environment(store)
}
