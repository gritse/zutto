//
//  Array+SidebarFolderMove.swift
//  Zutto
//

import Foundation

nonisolated extension Array where Element == SidebarFolder {
    /// What a drop of the list's own move (`onMove`) among a group's folders asks: the
    /// folders at the dragged offsets, and the folder at the place the list reports,
    /// which they are to stand before, or `nil` when the place is past the last. The
    /// place counts the dragged folders still among them, so a folder dropped where it
    /// stands names itself or the next one, which the ask leaves alone. An offset that
    /// is not among the folders is left out, so that it asks nothing.
    func drop(of offsets: IndexSet, at place: Int) -> (dragged: [WorkspaceFolder.ID], target: WorkspaceFolder.ID?) {
        let dragged = offsets.filter { indices.contains($0) }.map { self[$0].id }
        let target = indices.contains(place) ? self[place].id : nil

        return (dragged, target)
    }
}
