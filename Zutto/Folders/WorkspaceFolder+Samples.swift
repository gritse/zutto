//
//  WorkspaceFolder+Samples.swift
//  Zutto
//

nonisolated extension WorkspaceFolder {
    /// A folder of this Mac's catalog.
    static func sample(id: String = "7E0F1A2B-3C4D-4E5F-8A6B-7C8D9E0F1A2B", name: String = "Infra", on machine: CatalogMachine = .thisMac) -> WorkspaceFolder {
        WorkspaceFolder(id: ID(machine: machine, folder: id), name: name)
    }
}
