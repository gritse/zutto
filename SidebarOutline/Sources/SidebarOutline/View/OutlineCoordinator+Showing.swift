//
//  OutlineCoordinator+Showing.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

// From what is shown to what is to be shown.
extension OutlineCoordinator {
    func show(_ nodes: [OutlineNode<Item>], selection: ID?, isAnimated: Bool) {
        let new = OutlineTree(nodes)
        let isFirst = boxes.isEmpty

        isApplying = true

        defer {
            isApplying = false
        }

        follow(actions)
        keep(nodes)

        // A drag from here goes on with the rows it began with: AppKit forgets where it
        // would land when a row comes or goes, and drops nothing then.
        guard dragged.isEmpty else {
            waiting = OutlineWaiting(nodes: nodes, selection: selection, isAnimated: isAnimated)

            return
        }

        // Nothing moves before the eyes at the first look, nor where there is no window.
        change(to: new, isAnimated: isAnimated && !isFirst && outline.window != nil)
        expand(as: new)
        mark(selection)

        boxes = boxes.filter { new.contains($0.key) }
        cells = cells.filter { new.contains($0.key) }

        showPopover()
    }

    private func follow(_ actions: OutlineActions<ID>) {
        let types = actions.move.map { [$0.type] } ?? []

        if outline.registeredDraggedTypes != types {
            outline.unregisterDraggedTypes()
            outline.registerForDraggedTypes(types)
        }

        outline.refusesFirstResponder = actions.refusesKeyboard
    }

    private func showPopover() {
        popover.show(actions.popover, on: outline) { id in
            let row = outline.row(forItem: box(id))

            return row >= 0 ? outline.frameOfCell(atColumn: 0, row: row) : nil
        }
    }

    /// Hands every item to its box, and every row that has been shown its view anew:
    /// SwiftUI finds what changed in it, and the row keeps its state.
    private func keep(_ nodes: [OutlineNode<Item>]) {
        for node in nodes {
            let id = node.item.id

            if let box = boxes[id] {
                box.node = node
            } else {
                boxes[id] = OutlineBox(node)
            }

            if let box = boxes[id], let cell = cells[id] {
                (cell.hosted as? NSHostingView<OutlineRowRoot<Row>>)?.rootView = root(of: box, look: cell.look)
            }

            keep(node.children)
        }
    }

    /// Takes the steps to the new tree one by one, in the outline and in `tree` alike, as
    /// AppKit reads the tree back meanwhile.
    private func change(to new: OutlineTree<ID>, isAnimated: Bool) {
        let steps = OutlineDiff.steps(from: tree, to: new)

        guard !steps.isEmpty else {
            return
        }

        let animation: NSTableView.AnimationOptions = isAnimated ? .effectGap : []

        outline.beginUpdates()

        for step in steps {
            take(step, animation: animation)
        }

        outline.endUpdates()
    }

    private func take(_ step: OutlineStep<ID>, animation: NSTableView.AnimationOptions) {
        switch step {
        case .remove(let id):
            let parent = tree.parent(of: id)
            let index = tree.children(of: parent).firstIndex(of: id) ?? 0

            tree.take(step)
            outline.removeItems(at: [index], inParent: parent.flatMap(box), withAnimation: animation)

        case .insert(_, let index, let parent):
            tree.take(step)
            outline.insertItems(at: [index], inParent: parent.flatMap(box), withAnimation: animation)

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
