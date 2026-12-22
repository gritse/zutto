//
//  OutlineCoordinator+Showing.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

// From what is shown to what is to be shown.
extension OutlineCoordinator {
    /// Shows other nodes, without any animation, as SwiftUI's list does in Zutto.
    func show(_ nodes: [OutlineNode<Item>], selection: ID?) {
        let new = OutlineTree(nodes)

        isApplying = true

        defer {
            isApplying = false
        }

        follow(actions)

        var kept: Set<ID> = []

        keep(nodes, among: &kept)

        // A drag goes on with the rows it began with, or came to: AppKit forgets where it
        // would land when a row comes or goes, and drops nothing then.
        guard dragged.isEmpty, !isVisited else {
            waiting = OutlineWaiting(nodes: nodes, selection: selection)

            return
        }

        // AppKit slides rows to their places if it has the time.
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        change(to: new)
        expand(as: new)
        indentRows()
        NSAnimationContext.endGrouping()

        outline.hideArrowsLeftBehind()

        mark(selection)

        boxes = boxes.filter { new.contains($0.key) }
        cells = cells.filter { new.contains($0.key) }

        placePopover()
    }

    /// Shows what came during a drag that has ended.
    func showWhatWaited() {
        guard dragged.isEmpty, !isVisited, let waiting else {
            return
        }

        self.waiting = nil
        show(waiting.nodes, selection: waiting.selection)
    }

    private func follow(_ actions: OutlineActions<ID>) {
        let types = [actions.move?.type].compactMap(\.self) + (actions.incoming?.pasteboardTypes ?? [])

        if Set(outline.registeredDraggedTypes) != Set(types) {
            outline.unregisterDraggedTypes()
            outline.registerForDraggedTypes(types)
        }
    }

    /// Hands every item to its box, and every row that has been shown its view anew:
    /// SwiftUI finds what changed in it, and the row keeps its state. An id that comes twice
    /// counts where it comes first, as in the tree.
    private func keep(_ nodes: [OutlineNode<Item>], among kept: inout Set<ID>) {
        for node in nodes where kept.insert(node.item.id).inserted {
            let id = node.item.id

            if let box = boxes[id] {
                box.node = node
            } else {
                boxes[id] = OutlineBox(node)
            }

            if let box = boxes[id], let cell = cells[id] {
                (cell.hosted as? NSHostingView<OutlineRowRoot<Row>>)?.rootView = root(of: box, look: cell.look)
            }

            keep(node.children, among: &kept)
        }
    }

    /// Takes the steps to the new tree one by one, in the outline and in `tree` alike, as
    /// AppKit reads the tree back meanwhile.
    private func change(to new: OutlineTree<ID>) {
        let steps = OutlineDiff.steps(from: tree, to: new)

        guard !steps.isEmpty else {
            return
        }

        outline.beginUpdates()

        for step in steps {
            take(step)
        }

        outline.endUpdates()
    }

    private func take(_ step: OutlineStep<ID>) {
        switch step {
        case .remove(let id):
            let parent = tree.parent(of: id)
            let index = tree.children(of: parent).firstIndex(of: id) ?? 0

            tree.take(step)
            outline.removeItems(at: [index], inParent: parent.flatMap(box))

        case .insert(_, let index, let parent):
            tree.take(step)
            outline.insertItems(at: [index], inParent: parent.flatMap(box))

        case .move(let id, let index, let parent):
            let old = tree.parent(of: id)
            let oldIndex = tree.children(of: old).firstIndex(of: id) ?? 0

            tree.take(step)
            outline.moveItem(at: oldIndex, inParent: old.flatMap(box), to: index, inParent: parent.flatMap(box))
        }
    }

    /// Collapses and expands what is to be, from the top down: AppKit knows of an item
    /// only once what it is under was expanded.
    private func expand(as new: OutlineTree<ID>) {
        for id in new.everything {
            guard let box = boxes[id], box.node.isExpandable, outline.isItemExpanded(box) != new.isExpanded(id) else {
                continue
            }

            if new.isExpanded(id) {
                outline.expandItem(box)
            } else {
                outline.collapseItem(box)
            }
        }

        tree = new
    }

    /// Has every row show its cell and its arrow at the level it is at now.
    private func indentRows() {
        outline.enumerateAvailableRowViews { rowView, row in
            guard row >= 0, let rowView = rowView as? OutlineRowView else {
                return
            }

            rowView.pinCell(at: self.outline.frameOfCell(atColumn: 0, row: row))
            rowView.placeArrow(at: self.outline.frameOfOutlineCell(atRow: row))
        }
    }

    /// Selects the row of the selected item, or none while it has no row.
    private func mark(_ selection: ID?) {
        self.selection = selection

        let row = selection.flatMap(box).map { outline.row(forItem: $0) } ?? -1

        guard row != outline.selectedRow else {
            return
        }

        if row >= 0 {
            outline.selectRowIndexes([row], byExtendingSelection: false)
        } else {
            outline.deselectAll(nil)
        }
    }
}
