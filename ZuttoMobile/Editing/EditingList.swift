//
//  EditingList.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The list while it is edited: each machine with its buttons, and its workspaces and
/// folders to drag into another order. Every folder is a section of its own, so that a
/// row dragged from one section to another goes into the folder or out of it.
///
/// A section that is put in another order has nothing in it but the rows that are
/// dragged: the system reports a drop at a wrong place otherwise.
struct EditingList: View {
    @Environment(ZuttoStore.self) private var store

    /// Whether a machine's list is how it is now: one that is not is greyed out.
    let isReached: (Machine) -> Bool

    let edit: (Machine) -> Void
    let add: () -> Void

    var body: some View {
        List {
            if store.isDemo {
                DemoSection()
            }

            if store.storage == .notSaved {
                NotSavedSection()
            }

            if store.isDemo, store.machines.isEmpty {
                DemoIsEmptySection(add: add)
            }

            ForEach(store.machines) { machine in
                Section {
                    // What is on a machine nobody knows yet is not nothing.
                    if let items = machine.items {
                        EditingRows(
                            items: items,
                            place: .topLevel(of: machine.id),
                            canChange: machine.takesChanges,
                            isReached: isReached(machine)
                        )
                    }
                } header: {
                    EditingMachineHeader(machine: machine) { edit(machine) }
                }

                ForEach((machine.items ?? []).allFolders) { folder in
                    Section {
                        EditingRows(
                            items: folder.items,
                            place: .folder(folder.id),
                            canChange: machine.takesChanges,
                            isReached: isReached(machine)
                        )
                    } header: {
                        EditingFolderHeader(folder: folder)
                            .opacity(isReached(machine) ? 1 : 0.4)
                    }
                }
            }
        }
        .reorderContainer(for: EditingItem.self, in: ListPlace.self) { difference in
            move(difference.sources, to: difference.destination)
        }
        .holdingLists(of: store)
    }

    private func move(_ rows: [EditingItem.ID], to destination: ReorderDifference<EditingItem.ID, ListPlace>.Destination) {
        let items = rows.compactMap(\.item)

        // An empty place's own row is nothing to move.
        guard !items.isEmpty else {
            return
        }

        store.move(items, before: destination.position.item?.item, in: destination.collectionID)
    }
}

#Preview {
    EditingList(isReached: { _ in true }, edit: { _ in }, add: {})
        .environment(ZuttoStore.preview())
}
