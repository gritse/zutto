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

    /// Tells of an item the person expanded, or a drag that rested on it. AppKit then
    /// expands what was expanded in it, which is no news.
    func didExpand(_ notification: Notification) {
        guard let id = item(of: notification), !tree.isExpanded(id) else {
            return
        }

        report(id, isExpanded: true)
    }

    /// Notes the item the person collapses: AppKit collapses everything in it first, and
    /// says so for each, though those stay expanded for when it is expanded again.
    func willCollapse(_ notification: Notification) {
        collapsing = collapsing ?? item(of: notification)
    }

    func didCollapse(_ notification: Notification) {
        guard let id = item(of: notification), id == collapsing else {
            return
        }

        collapsing = nil
        report(id, isExpanded: false)
    }

    private func report(_ id: ID, isExpanded: Bool) {
        // The outline shows it already.
        tree.setExpanded(id, isExpanded)
        actions.expansionChanged(id, isExpanded)
    }

    /// The item the person folded, or `nil` while the outline follows what it was handed.
    private func item(of notification: Notification) -> ID? {
        isApplying ? nil : id(of: notification.userInfo?["NSObject"])
    }

    /// A click on a row that collapses and expands with one. AppKit calls it when the
    /// button comes up and no drag began, and not for a click on the arrow.
    func toggleClickedRow() {
        guard let box = box(outline.item(atRow: outline.clickedRow)), box.node.togglesOnClick else {
            return
        }

        toggle(box)
    }

    /// At once, as in SwiftUI's list: only AppKit's own arrow slides the rows.
    func toggle(_ box: Box) {
        if outline.isItemExpanded(box) {
            outline.collapseItem(box)
        } else {
            outline.expandItem(box)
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
