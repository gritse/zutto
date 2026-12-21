//
//  OutlineMove.swift
//  SidebarOutline
//

import AppKit

/// How rows are dragged to another place: see `SidebarOutline.onMove`.
struct OutlineMove<ID: Hashable & Sendable> {
    let type: NSPasteboard.PasteboardType
    let rule: (OutlineDrop<ID>, OutlineTree<ID>) -> OutlinePlace<ID>?
    let perform: ([ID], OutlinePlace<ID>) -> Void
}
