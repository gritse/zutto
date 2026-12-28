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

            tick(result, in: folders)
        }
    }

    /// Ticks these and nothing else, and each folder all of whose workspaces are among them. No folder is named as
    /// ticked or unticked by it, as a person's tap does.
    private mutating func tick(_ items: Set<ListItem.ID>, in folders: [ListItem.ID: Set<ListItem.ID>]) {
        ticked = items

        // A folder without workspaces has nothing to tick.
        for (folder, workspaces) in folders {
            if !workspaces.isEmpty, workspaces.isSubset(of: items) {
                ticked.insert(folder)
            } else {
                ticked.remove(folder)
            }
        }
    }

    /// The workspaces that can be ticked and closed now, in the list's order: those of the machines that are
    /// connected.
    static func selectable(on machines: [Machine]) -> [Workspace] {
        machines.filter(\.takesChanges).flatMap { $0.workspaces ?? [] }
    }

    /// The ticked ones of them. One whose machine went meanwhile stays ticked for when it is back.
    func workspaces(on machines: [Machine]) -> [Workspace] {
        Self.selectable(on: machines).filter { ticked.contains(.workspace($0.id)) }
    }

    func isAll(on machines: [Machine]) -> Bool {
        workspaces(on: machines).count == Self.selectable(on: machines).count
    }

    /// Ticks all of them, whatever was ticked before, or none once all are.
    mutating func toggleAll(on machines: [Machine]) {
        let all = Set(Self.selectable(on: machines).map { ListItem.ID.workspace($0.id) })

        tick(isAll(on: machines) ? [] : all, in: machines.flatMap { $0.items ?? [] }.folderContents)
    }
}
