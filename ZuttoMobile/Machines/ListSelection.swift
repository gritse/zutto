//
//  ListSelection.swift
//  Zutto
//

import ZuttoEngine

/// What is ticked in the list while the person selects. A folder's tick is all of its
/// workspaces': ticking it ticks them, at any depth, and it is ticked as long as they
/// all are.
struct ListSelection: Equatable {
    private(set) var ticked: Set<ListItem.ID> = []

    /// The ticks, as the list binds to them.
    ///
    /// - Parameter folders: Each folder with the workspaces in it, at any depth.
    subscript(in folders: [ListItem.ID: Set<ListItem.ID>]) -> Set<ListItem.ID> {
        get {
            ticked
        }

        set {
            var result = newValue

            for folder in newValue.subtracting(ticked) {
                result.formUnion(folders[folder] ?? [])
            }

            for folder in ticked.subtracting(newValue) {
                result.subtract(folders[folder] ?? [])
            }

            // A folder without workspaces has nothing to tick.
            for (folder, workspaces) in folders {
                if !workspaces.isEmpty, workspaces.isSubset(of: result) {
                    result.insert(folder)
                } else {
                    result.remove(folder)
                }
            }

            ticked = result
        }
    }
}
