//
//  DemoTab.swift
//  SidebarOutlineDemo
//

import CoreTransferable
import UniformTypeIdentifiers

/// A tab that is dragged, kept to the app's own process as Zutto's `DraggedTab` is.
nonisolated struct DemoTab: Codable, Identifiable, Sendable, Transferable {
    let id: Int

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .demoTab)
            .visibility(.ownProcess)
    }
}

nonisolated extension UTType {
    /// Declared in the demo's `Info.plist`, with a capital letter as Zutto's: SwiftUI writes
    /// it in lower case.
    static let demoTab = UTType(exportedAs: "com.secfolder.Zutto.SidebarOutlineDemo.Tab", conformingTo: .data)
}
