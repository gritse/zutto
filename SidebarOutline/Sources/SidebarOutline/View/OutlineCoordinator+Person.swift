//
//  OutlineCoordinator+Person.swift
//  SidebarOutline
//

import AppKit

// What the person selects, collapses, expands and clicks.
extension OutlineCoordinator {
    /// Tells of the row the person selected. A selection that went, as its folder was
    /// collapsed, is no choice of theirs: the item stays the selected one.
    func selectionChanged() {
        guard !isApplying, let id = id(of: outline.item(atRow: outline.selectedRow)), id != selection else {
            return
        }

        selection = id
        select(id)
    }

    /// Tells of an item the person collapsed or expanded, or a drag that rested on it.
    func expansionChanged(_ notification: Notification, isExpanded: Bool) {
        guard !isApplying, let id = id(of: notification.userInfo?["NSObject"]) else {
            return
        }

        // The outline shows it already.
        tree.setExpanded(id, isExpanded)
        actions.expansionChanged(id, isExpanded)
    }

    /// A click on a row that collapses and expands with one. AppKit calls it when the
    /// button comes up and no drag began, and not for a click on the arrow.
    func toggleClickedRow() {
        guard let box = box(outline.item(atRow: outline.clickedRow)), box.node.togglesOnClick else {
            return
        }

        if outline.isItemExpanded(box) {
            outline.animator().collapseItem(box)
        } else {
            outline.animator().expandItem(box)
        }
    }

    func reportDoubleClick() {
        guard let box = box(outline.item(atRow: outline.clickedRow)) else {
            return
        }

        if box.node.togglesOnClick {
            // The second of two quick clicks, which is a click like the first.
            toggleClickedRow()
        } else if box.node.isSelectable {
            actions.doubleClicked?(box.id)
        }
    }
}
