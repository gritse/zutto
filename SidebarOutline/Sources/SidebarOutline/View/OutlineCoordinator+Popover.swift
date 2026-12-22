//
//  OutlineCoordinator+Popover.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

extension OutlineCoordinator {
    /// Has the popover point at its item's row, or the icon in it, wherever that is now.
    func placePopover() {
        if let shown = actions.popover?.shown {
            popoverPlace.spot = shown.spot

            if popoverPlace.id != shown.id {
                popoverPlace.id = shown.id
            }
        }

        guard let spot = popoverPlace.spot else {
            return
        }

        let frame = frame(of: spot)

        if popoverPlace.frame != frame {
            popoverPlace.frame = frame
        }
    }

    /// Where a spot is, from the outline's top leading corner, or `nil` without a row. A row
    /// whose icon has not been laid out yet, or that has none, stands for it.
    private func frame(of spot: OutlineSpot<ID>) -> CGRect? {
        let row = outline.row(forItem: box(spot.id))

        guard row >= 0 else {
            return nil
        }

        let cell = outline.frameOfCell(atColumn: 0, row: row)

        guard case .icon(let id) = spot, let icon = cells[id]?.look.iconFrame else {
            return outline.convert(cell, to: scrollView)
        }

        return outline.convert(icon.offsetBy(dx: cell.minX, dy: cell.minY), to: scrollView)
    }
}
