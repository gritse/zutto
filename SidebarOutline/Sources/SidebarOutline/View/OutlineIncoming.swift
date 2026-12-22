//
//  OutlineIncoming.swift
//  SidebarOutline
//

import AppKit
import UniformTypeIdentifiers

/// What is dragged onto rows from elsewhere: see `SidebarOutline.onDrop`.
struct OutlineIncoming<ID: Hashable & Sendable> {
    let type: UTType
    let isTaken: (ID) -> Bool
    let perform: ([Data], ID) -> Void

    /// What the outline registers for. SwiftUI writes a type in lower case, however it was
    /// declared, and AppKit takes the two for different ones.
    var pasteboardTypes: [NSPasteboard.PasteboardType] {
        Set([type.identifier, type.identifier.lowercased()]).map { NSPasteboard.PasteboardType($0) }
    }

    /// The type as it is among those of a drag, or `nil` when it is not.
    func type(among types: [NSPasteboard.PasteboardType]?) -> NSPasteboard.PasteboardType? {
        types?.first { $0.rawValue.caseInsensitiveCompare(type.identifier) == .orderedSame }
    }
}
