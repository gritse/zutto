//
//  WorkspaceQuestions.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a workspace's row asks, over the row: whether to close it, which ends its tabs,
/// a name, a new folder's name, an icon, and all of its look.
struct WorkspaceQuestions: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace
    @Binding var prompts: WorkspacePrompts

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Close “\(workspace.label)”?", item: $prompts.closing, titleVisibility: .visible) { question in
                Button("Close", role: .destructive) { store.close(question) }
            } message: { question in
                Text("This ends ^[\(question.tabs.count) tab](inflect: true) and everything that runs there.")
            }
            .renameAlert(title: "Rename Workspace", name: workspace.name ?? "", prompt: workspace.label, isPresented: $prompts.isRenaming) { name in
                store.rename(workspace.id, to: name)
            }
            .renameAlert(title: "New Folder", name: "", prompt: ZuttoStore.newFolderName, button: "Create", isPresented: $prompts.isNamingFolder) { name in
                moveToNewFolder(named: name)
            }
            .sheet(isPresented: $prompts.isChoosingIcon) {
                WorkspaceIconSheet(chosen: workspace.icon, color: workspace.color?.color ?? .accentColor) { icon in
                    store.setIcon(icon, of: workspace.id)
                }
            }
            .sheet(isPresented: $prompts.isEditing) {
                WorkspaceSheet(workspace: workspace)
            }
    }

    private func moveToNewFolder(named name: String) {
        withAnimation {
            if let folder = store.makeFolder(on: workspace.id.machine, named: name) {
                store.move([.workspace(workspace.id)], before: nil, in: .folder(folder))
            }
        }
    }
}
