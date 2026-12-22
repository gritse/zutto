//
//  OutlineCoordinator+Popover.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

extension OutlineCoordinator {
    /// Has the popover point at its item's row, wherever that is now.
    func placePopover() {
        guard let id = actions.popover?.item.wrappedValue ?? popoverPlace.id else {
            return
        }

        let row = outline.row(forItem: box(id))
        let frame = row < 0 ? nil : outline.convert(outline.frameOfCell(atColumn: 0, row: row), to: scrollView)

        if popoverPlace.id != id {
            popoverPlace.id = id
        }

        if popoverPlace.frame != frame {
            popoverPlace.frame = frame
        }
    }
}
