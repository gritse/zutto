//
//  WorkspacePage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// One workspace: what the engine says of it, its tabs, which are dragged into
/// another order, and what can be changed of it. The workspace is looked up by its
/// id, as a navigation path holds it: one that went shows that it is gone.
struct WorkspacePage: View {
    @Environment(ZuttoStore.self) private var store

    let id: Workspace.ID

    var body: some View {
        if let workspace = store.workspace(id) {
            List {
                Section("Workspace") {
                    fact("Label", workspace.label)
                    fact("Name", workspace.name ?? "none")
                    fact("Takes Changes", workspace.takesChanges ? "yes" : "no")
                }

                // Nothing but the rows that are dragged: see `WorkspaceSection`.
                Section("Tabs") {
                    ForEach(workspace.tabs) { tab in
                        TabLink(tab: tab)
                    }
                    .reorderable(collectionID: id)
                }

                Section("Changes") {
                    Button("New Tab") {
                        store.newTab(in: id)
                    }

                    RenameButton(name: workspace.name) {
                        store.rename(id, to: $0)
                    }

                    Menu {
                        Button("The Top Level") {
                            store.move([.workspace(id)], before: nil, in: .topLevel(of: id.machine))
                        }

                        ForEach(store.machine(id.machine)?.folders ?? []) { folder in
                            Button(folder.name) {
                                store.move([.workspace(id)], before: nil, in: .folder(folder.id))
                            }
                        }
                    } label: {
                        // The whole row opens the menu, as a button's row does.
                        Text("Move to")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    CloseButton(title: "Close Workspace…") {
                        store.closingQuestion(for: id)
                    }
                }
            }
            .reorderContainer(for: WorkspaceTab.self, in: Workspace.ID.self) { difference in
                // What the system reports is what the engine's `move` takes.
                store.move(difference.sources, before: difference.destination.position.item, in: difference.destination.collectionID)
            }
            .holdingLists(of: store)
            .animation(.default, value: workspace.tabs)
            .navigationTitle(workspace.label)
        } else {
            Text("This workspace is gone.")
                .accessibilityIdentifier("workspace gone")
        }
    }

    /// A row that is one element to whoever reads the screen, a test among them.
    private func fact(_ title: String, _ value: String) -> some View {
        LabeledContent(title, value: value)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("fact " + title)
    }
}
