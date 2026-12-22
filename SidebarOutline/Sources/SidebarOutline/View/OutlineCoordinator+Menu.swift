//
//  OutlineCoordinator+Menu.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

extension OutlineCoordinator {
    /// The menu of a row, or of the empty space for a row that is none.
    func menu(ofRow row: Int) -> NSMenu? {
        let id = id(of: outline.item(atRow: row))

        guard let menu = actions.menu, menu.isOffered(id) else {
            return nil
        }

        return NSHostingMenu(rootView: menu.content(id))
    }

    /// Opens an item's menu for VoiceOver, whose own way opens the selected row's, and says
    /// whether it has one.
    func showMenu(of box: Box) -> Bool {
        guard let menu = actions.menu, menu.isOffered(box.id) else {
            return false
        }

        outline.showMenu(ofItem: box)

        return true
    }
}
