//
//  OutlineMenu.swift
//  SidebarOutline
//

import SwiftUI

/// The menus of the rows: see `SidebarOutline.rowMenu`.
struct OutlineMenu<ID: Hashable & Sendable> {
    let isOffered: (ID?) -> Bool
    let content: (ID?) -> AnyView
}
