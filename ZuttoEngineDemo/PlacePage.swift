//
//  PlacePage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A place of a machine's list, its top level or a folder: the workspaces and
/// folders there, which are dragged into another order, and a workspace made there.
struct PlacePage: View {
    @Environment(ZuttoStore.self) private var store

    let place: ListPlace

    var body: some View {
        if let items {
            List {
                if items.isEmpty {
                    Section {
                        Text("Nothing here")
                            .foregroundStyle(.secondary)
                    }
                }

                // Nothing but the rows that are dragged: see `WorkspaceSection`. The
                // place is the collection's id, as it names the list that is put in
                // another order, and its machine.
                Section {
                    ForEach(items) { item in
                        // `ListItem` has two cases: both are listed.
                        switch item {
                        case .workspace(let workspace):
                            NavigationLink(value: Route.workspace(workspace.id)) {
                                Label(workspace.label, systemImage: "terminal")
                            }
                            .accessibilityIdentifier("placed workspace " + workspace.label)

                        case .folder(let folder):
                            NavigationLink(value: Route.place(.folder(folder.id))) {
                                Label(folder.name, systemImage: "folder")
                            }
                            .accessibilityIdentifier("placed folder " + folder.name)
                        }
                    }
                    .reorderable(collectionID: place)
                }

                Section {
                    Button("New Workspace Here") {
                        store.newWorkspace(on: place.machine, in: folder)
                    }
                }
            }
            .reorderContainer(for: ListItem.self, in: ListPlace.self) { difference in
                // What the system reports is what the engine's `move` takes.
                store.move(difference.sources, before: difference.destination.position.item, in: difference.destination.collectionID)
            }
            .holdingLists(of: store)
            .animation(.default, value: items)
            .navigationTitle(title)
        } else {
            Text("This place is gone.")
                .accessibilityIdentifier("place gone")
        }
    }

    /// The folder the place is, or `nil` for a machine's top level.
    private var folder: WorkspaceFolder.ID? {
        // `ListPlace` has two cases: both are listed.
        switch place {
        case .topLevel: nil
        case .folder(let folder): folder
        }
    }

    /// What stands there, or `nil` when the machine or the folder is gone, or the
    /// machine's list is not known yet.
    private var items: [ListItem]? {
        let machine = store.machine(place.machine)

        guard let folder else {
            return machine?.items
        }

        return machine?.folders.first { $0.id == folder }?.items
    }

    private var title: String {
        guard let folder else {
            return "Top Level"
        }

        return store.machine(place.machine)?.folders.first { $0.id == folder }?.name ?? "Folder"
    }
}
