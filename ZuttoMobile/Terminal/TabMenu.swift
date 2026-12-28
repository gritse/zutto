//
//  TabMenu.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What can be done with the tab whose terminal is open. The icon and the colour are its
/// workspace's, as a tab has none of its own.
struct TabMenu: View {
    @Environment(ZuttoStore.self) private var store

    let tab: WorkspaceTab
    let openTab: (WorkspaceTab.ID) -> Void

    @State private var closing: ClosingQuestion?
    @State private var isRenaming = false
    @State private var isChoosingIcon = false

    var body: some View {
        let workspace = store.workspace(tab.workspace)

        Menu("More", systemImage: "ellipsis") {
            Section {
                Button("New Tab", systemImage: "plus") { makeTab() }
            }

            Section {
                Button("Rename", systemImage: "pencil") { isRenaming = true }
                Button("Change Icon", systemImage: "square.grid.2x2") { isChoosingIcon = true }
                WorkspaceColorPicker(workspace: tab.workspace)
            }

            // A pinch over the terminal changes it.
            if store.terminalTextSize != ZuttoStore.standardTerminalTextSize {
                Section {
                    Button("Default Text Size", systemImage: "textformat.size") {
                        store.terminalTextSize = ZuttoStore.standardTerminalTextSize
                    }
                }
            }

            Section {
                Button("Close Tab", systemImage: "xmark", role: .destructive) { close() }
            }
        }
        .disabled(!tab.takesChanges)
        .confirmationDialog("Close “\(tab.label)”?", item: $closing, titleVisibility: .visible) { question in
            Button("Close", role: .destructive) { store.close(question) }
        } message: { question in
            ClosingText.ofTab(question)
        }
        .renameAlert(title: "Rename Tab", name: tab.name ?? "", prompt: tab.label, isPresented: $isRenaming) { name in
            store.rename(tab.id, to: name)
        }
        .sheet(isPresented: $isChoosingIcon) {
            WorkspaceIconSheet(chosen: workspace?.icon, color: workspace?.color?.color ?? .accentColor) { icon in
                store.setIcon(icon, of: tab.workspace)
            }
        }
    }

    /// What went wrong is said by the failure's own notice.
    private func makeTab() {
        if let new = store.newTab(beside: tab) {
            openTab(new)
        }
    }

    private func close() {
        closing = store.closeUnlessAsking(store.closingQuestion(for: tab.id))
    }
}

#Preview {
    let store = ZuttoStore.preview()

    TabMenu(tab: store.tabsWithNews[0]) { _ in }
        .environment(store)
}
