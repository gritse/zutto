//
//  FolderActions.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a swipe on a folder offers, and touching and holding it unless the person
/// selects: a name, and ungrouping it, which takes the folder away and leaves what is
/// in it in its place.
struct FolderActions: ViewModifier {
    @Environment(\.editMode) private var editMode
    @Environment(ZuttoStore.self) private var store

    let folder: WorkspaceFolder

    @State private var isRenaming = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                if editMode?.wrappedValue.isEditing != true {
                    FolderMenuItems(folder: folder, rename: { isRenaming = true }, ungroup: { ungroup() })
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if folder.takesChanges {
                    Button("Ungroup", systemImage: "folder.badge.minus") { ungroup() }
                        .tint(.red)

                    Button("Rename", systemImage: "pencil") { isRenaming = true }
                        .tint(.blue)
                }
            }
            .renameAlert(title: "Rename Folder", name: folder.name, prompt: folder.name, isPresented: $isRenaming) { name in
                store.rename(folder.id, to: name)
            }
    }

    private func ungroup() {
        withAnimation {
            store.delete(folder.id)
        }
    }
}
