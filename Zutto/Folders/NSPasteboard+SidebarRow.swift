//
//  NSPasteboard+SidebarRow.swift
//  Zutto
//

import AppKit

nonisolated extension NSPasteboard.PasteboardType {
    /// A row of the sidebar that is dragged in it. Which one is not on the pasteboard, as
    /// the drag never leaves the sidebar.
    static let zuttoSidebarRow = Self("com.secfolder.Zutto.sidebar-row")
}
