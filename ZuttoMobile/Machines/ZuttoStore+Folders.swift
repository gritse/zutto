//
//  ZuttoStore+Folders.swift
//  Zutto
//

import Foundation
import ZuttoEngine

extension ZuttoStore {
    /// What a folder is called that was given no name.
    static let newFolderName = String(localized: "New Folder")

    /// Makes a folder with a name as it was typed, or the usual one for none.
    @discardableResult
    func makeFolder(on machine: Machine.ID, named typed: String) -> WorkspaceFolder.ID? {
        let isBlank = typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return newFolder(on: machine, named: isBlank ? Self.newFolderName : typed)
    }

    /// Takes a workspace out of its folder and puts it right after the folder.
    func takeOut(_ workspace: Workspace.ID, of folder: WorkspaceFolder.ID) {
        let machine = workspace.machine

        guard let (next, place) = self.machine(machine)?.items?.place(after: folder, in: .topLevel(of: machine)) else {
            return
        }

        move([.workspace(workspace)], before: next, in: place)
    }
}
