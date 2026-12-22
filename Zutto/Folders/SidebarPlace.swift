//
//  SidebarPlace.swift
//  Zutto
//

import SidebarOutline

/// Where something dragged in the sidebar goes: into a group, right in it or in one of
/// its folders, before a row there or last. It names the row to stand before and no
/// index, so that a change made meanwhile, here or by another Zutto, cannot make it
/// another place.
nonisolated struct SidebarPlace: Equatable, Sendable {
    /// The group, by its machine.
    let section: SidebarSection.ID

    /// The catalog's id of the folder, or `nil` for the group's top level.
    var folder: String?

    /// The workspace or the folder there to stand before, or `nil` for the end.
    var before: SidebarRowID?
}

nonisolated extension SidebarPlace {
    /// What a place in the sidebar's outline is: on a folder is its end, and the root is
    /// This Mac's group, as only the sidebar without groups has anything but headers
    /// there. `nil` for a place that is none here, on a header or a workspace, or under a
    /// workspace: `SidebarDropRule` never answers with one.
    init?(_ place: OutlinePlace<SidebarRowID>) {
        switch place {
        case .on(.folder(let folder)):
            self.init(in: folder)

        case .between(parent: .folder(let folder), let before):
            self.init(in: folder, before: before)

        case .between(parent: .section(let section), let before):
            self.init(section: section, before: before)

        case .between(parent: nil, let before):
            self.init(section: .thisMac, before: before)

        case .on, .between(parent: .workspace, _):
            return nil
        }
    }

    /// A place in a folder, in its machine's group.
    init(in folder: WorkspaceFolder.ID, before: SidebarRowID? = nil) {
        self.init(section: SidebarSection.ID(machine: folder.machine.remoteName), folder: folder.folder, before: before)
    }
}
