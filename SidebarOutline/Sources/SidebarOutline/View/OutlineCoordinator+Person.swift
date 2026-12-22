//
//  OutlineCoordinator+Person.swift
//  SidebarOutline
//

import AppKit

// What the person selects, collapses, expands and clicks.
extension OutlineCoordinator {
    /// The rows a click selects: the one that is selected stays where the click selects
    /// none, as one with ⌘ on it does, or a row that cannot be.
    func selection(for proposed: IndexSet) -> IndexSet {
        guard let row = proposed.first, box(outline.item(atRow: row))?.node.isSelectable == true else {
            return outline.selectedRowIndexes
        }

        return proposed
    }

    /// Tells of the row the person selected. A selection that went, as its folder was
    /// collapsed, is no choice of theirs: the item stays the selected one.
    func selectionChanged() {
        guard !isApplying, let id = id(of: outline.item(atRow: outline.selectedRow)), id != selection else {
            return
        }

        selection = id
        select(id)
    }

    /// Notes the item the person collapses or expands, or a drag that rests on it. AppKit
    /// does the same with what is in it, and says so for each, all in one go: it collapses
    /// everything in an item before the item, though that stays expanded for the next time,
    /// and expands after it what it knows to have been expanded, though that may have been
    /// collapsed from outside meanwhile.
    func willFold(_ notification: Notification) {
        guard let id = item(of: notification), folding.map({ tree.isInside(id, $0) }) != true else {
            return
        }

        folding = id

        Task {
            folding = nil
        }
    }

    /// Tells of that item alone, as what is in it is as the nodes say, or with ⌥ of
    /// everything in it that AppKit collapsed or expanded.
    func didFold(_ notification: Notification, isExpanded: Bool) {
        guard let id = item(of: notification), id == folding || outline.foldsWhatIsInside else {
            return
        }

        // The outline shows it already.
        tree.setExpanded(id, isExpanded)
        actions.expansionChanged(id, isExpanded)
    }

    /// The item the person folded, or `nil` while the outline follows what it was handed.
    private func item(of notification: Notification) -> ID? {
        isApplying ? nil : id(of: notification.userInfo?["NSObject"])
    }

    /// A click on a row that collapses and expands with one: a header, as in a sidebar's
    /// `List`, sliding as its arrow does, and a row that says so, at once. AppKit calls it
    /// when the button comes up and no drag began, and not for a click on an arrow or on a
    /// button in the row.
    func toggleClickedRow() {
        guard let box = box(outline.item(atRow: outline.clickedRow)) else {
            return
        }

        if isHeaderThatFolds(box) {
            toggleSliding(box)
        } else if box.node.togglesOnClick {
            toggle(box)
        }
    }

    private func isHeaderThatFolds(_ box: Box) -> Bool {
        box.node.kind == .header && box.node.isExpandable
    }

    /// At once, as in SwiftUI's list: only AppKit's own arrow slides the rows.
    func toggle(_ box: Box) {
        if outline.isItemExpanded(box) {
            outline.collapseItem(box)
        } else {
            outline.expandItem(box)
        }
    }

    /// Collapses or expands a group as the arrow of its header does when it is clicked: the
    /// rows slide, and with ⌥ everything in the group is collapsed or expanded with it.
    ///
    /// - Parameter withChildren: Whether ⌥ is down now. Not the click's own keys: a button of
    ///   SwiftUI's acts after its click's event.
    func toggleSliding(_ box: Box, withChildren: Bool = NSEvent.modifierFlags.contains(.option)) {
        // What slides the rows stands in for the outline, and is another object: as AppKit's
        // own type it is asked as AppKit asks. As an `OutlineView`, which is final, Swift
        // would run the outline's own methods on it and write into what is not an outline.
        let sliding: NSOutlineView = outline.animator()

        NSAnimationContext.runAnimationGroup { _ in
            if outline.isItemExpanded(box) {
                sliding.collapseItem(box, collapseChildren: withChildren)
            } else {
                sliding.expandItem(box, expandChildren: withChildren)
            }
        } completionHandler: { [weak outline] in
            // Other headers may have slid under the pointer, or away from it.
            outline?.followPointer()
        }
    }

    func reportDoubleClick() {
        guard let box = box(outline.item(atRow: outline.clickedRow)) else {
            return
        }

        if box.node.togglesOnClick || isHeaderThatFolds(box) {
            // The second of two quick clicks, which is a click like the first.
            toggleClickedRow()
        } else if box.node.isSelectable {
            actions.doubleClicked?(box.id)
        }
    }
}
