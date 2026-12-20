//
//  WorkspaceFolder.swift
//  Zutto
//

import Foundation

/// A folder of workspaces in the sidebar, as the window mirrors it from a machine's
/// catalog (`CatalogFolder`): its name, and which it is, by the machine and the
/// catalog's id, as two Macs cloned from one disk can have the same ids. Which
/// workspaces are in it each workspace says (`Workspace.folder`).
nonisolated struct WorkspaceFolder: Identifiable, Equatable, Sendable {
    /// A folder of one machine's catalog.
    nonisolated struct ID: Hashable, Sendable {
        let machine: CatalogMachine

        /// The catalog's id of the folder.
        let folder: String
    }

    let id: ID

    var name: String

    /// What a folder is called when the person gave it no name.
    static var defaultName: String {
        String(localized: "New Folder")
    }
}
