//
//  OutlineIncoming.swift
//  SidebarOutline
//

import AppKit

/// What is dragged onto rows from elsewhere: see `SidebarOutline.onDrop`.
struct OutlineIncoming<ID: Hashable & Sendable> {
    let type: NSPasteboard.PasteboardType
    let isTaken: (ID) -> Bool
    let perform: ([Data], ID) -> Void
}
