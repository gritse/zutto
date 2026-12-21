//
//  UTType+ZuttoWorkspace.swift
//  Zutto
//

import UniformTypeIdentifiers

nonisolated extension UTType {
    /// A workspace of Zutto's that is being dragged in the sidebar. A type of its own, so
    /// that a dragged tab is not taken for a workspace, nor a workspace for a tab.
    ///
    /// The identifier is declared in `Zutto/Info.plist`, under `UTExportedTypeDeclarations`.
    /// The two must stay the same: an undeclared type cannot be dropped anywhere.
    static let zuttoWorkspace = UTType(exportedAs: "com.secfolder.Zutto.workspace", conformingTo: .data)
}
