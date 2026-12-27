//
//  FolderActions.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a swipe on a folder offers: ungrouping it, which takes the folder away and
/// leaves what is in it in its place, and a name.
struct FolderActions: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    let folder: WorkspaceFolder

    @State private var isRenaming = false

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if folder.takesChanges {
                    Button("Ungroup", systemImage: "folder.badge.minus") {
                        withAnimation {
                            store.delete(folder.id)
                        }
                    }
                    .tint(.red)

                    Button("Rename", systemImage: "pencil") { isRenaming = true }
                        .tint(.blue)
                }
            }
            .renameAlert(title: "Rename Folder", name: folder.name, prompt: folder.name, isPresented: $isRenaming) { name in
                store.rename(folder.id, to: name)
            }
    }
}
