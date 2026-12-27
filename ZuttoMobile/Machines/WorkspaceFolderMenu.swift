//
//  WorkspaceFolderMenu.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The folders a workspace can go to, those of its machine, a new one, and the way out
/// of the one it is in.
struct WorkspaceFolderMenu: View {
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace.ID
    let makeFolder: () -> Void

    var body: some View {
        let folders = store.machine(workspace.machine)?.items?.allFolders ?? []
        let current = folders.first { $0.items.contains { $0.id == .workspace(workspace) } }

        Menu("Move to Folder", systemImage: "folder") {
            Section {
                ForEach(folders.filter { $0.id != current?.id }) { folder in
                    Button(folder.name, systemImage: "folder") { move(to: folder) }
                }
            }

            Section {
                Button("New Folder", systemImage: "folder.badge.plus") { makeFolder() }
            }
        }

        if let current {
            Button("Remove from Folder", systemImage: "folder.badge.minus") { takeOut(of: current) }
        }
    }

    private func move(to folder: WorkspaceFolder) {
        withAnimation {
            store.move([.workspace(workspace)], before: nil, in: .folder(folder.id))
        }
    }

    private func takeOut(of folder: WorkspaceFolder) {
        withAnimation {
            store.takeOut(workspace, of: folder.id)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    Menu("Workspace") {
        if let workspace = store.machines[0].workspaces?.first {
            WorkspaceFolderMenu(workspace: workspace.id) {}
        }
    }
    .environment(store)
}
