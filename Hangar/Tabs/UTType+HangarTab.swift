//
//  UTType+HangarTab.swift
//  Hangar
//

import UniformTypeIdentifiers

nonisolated extension UTType {
    /// A tab of Hangar's that is being dragged. A type of its own, so that text dragged
    /// from another app is not taken for a tab.
    ///
    /// The identifier is declared in `Hangar/Info.plist`, under `UTExportedTypeDeclarations`.
    /// The two must stay the same: an undeclared type cannot be dropped anywhere.
    static let hangarTab = UTType(exportedAs: "com.secfolder.Hangar.tab", conformingTo: .data)
}
