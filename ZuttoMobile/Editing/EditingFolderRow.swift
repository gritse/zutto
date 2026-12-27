//
//  EditingFolderRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A folder while the list is edited. A folder has nothing to change but its name.
struct EditingFolderRow: View {
    @Environment(ZuttoStore.self) private var store

    let folder: WorkspaceFolder
    let canChange: Bool

    @State private var isRenaming = false
    @State private var isUngrouping = false

    var body: some View {
        EditingControls(
            name: folder.name,
            isShown: canChange,
            removeWords: "Ungroup \(folder.name)",
            remove: { isUngrouping = true },
            edit: { isRenaming = true }
        ) {
            ListRowLabel(title: folder.name, icon: .folder, signal: nil)
        }
        .confirmationDialog(Text("Ungroup “\(folder.name)”?"), isPresented: $isUngrouping, titleVisibility: .visible) {
            Button("Ungroup", role: .destructive) {
                withAnimation {
                    store.delete(folder.id)
                }
            }
        } message: {
            Text("The folder goes, and its workspaces stay in the list.")
        }
        .renameAlert(title: "Rename Folder", name: folder.name, prompt: folder.name, isPresented: $isRenaming) { name in
            store.rename(folder.id, to: name)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines[0].items?.allFolders ?? []) { folder in
        EditingFolderRow(folder: folder, canChange: true)
    }
    .environment(store)
}
