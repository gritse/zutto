//
//  UTType+ZuttoTab.swift
//  Zutto
//

import UniformTypeIdentifiers

nonisolated extension UTType {
    /// A tab of Zutto's that is being dragged. A type of its own, so that text dragged
    /// from another app is not taken for a tab.
    ///
    /// The identifier is declared in `Zutto/Info.plist`, under `UTExportedTypeDeclarations`.
    /// The two must stay the same: an undeclared type cannot be dropped anywhere.
    static let zuttoTab = UTType(exportedAs: "com.secfolder.Zutto.tab", conformingTo: .data)
}
