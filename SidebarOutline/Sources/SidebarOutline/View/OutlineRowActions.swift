//
//  OutlineRowActions.swift
//  SidebarOutline
//

import SwiftUI

/// The buttons of the rows: see `SidebarOutline.rowActions`.
struct OutlineRowActions<Item> {
    let isOffered: (Item) -> Bool
    let content: (Item) -> AnyView
}
