//
//  OutlineCoordinator+SetUp.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

// The views, set as SwiftUI sets those of a sidebar's `List` (measured on macOS 27.2: see
// `Fidelity/README.md` in the tests).
extension OutlineCoordinator {
    func setUp() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("row"))

        column.resizingMask = .autoresizingMask

        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.rowSizeStyle = .default
        // A row is as high as its view wants (`heightOfRowByItem`), not as AppKit measures it.
        outline.usesAutomaticRowHeights = false
        outline.intercellSpacing = NSSize(width: 3, height: 0)
        outline.indentationPerLevel = OutlineView.indentation
        outline.autoresizesOutlineColumn = false
        outline.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        outline.floatsGroupRows = false
        outline.allowsMultipleSelection = false
        outline.draggingDestinationFeedbackStyle = .sourceList
        outline.setDraggingSourceOperationMask(.move, forLocal: true)
        outline.setDraggingSourceOperationMask([], forLocal: false)

        outline.refusesFirstResponder = true
        outline.menuOfRow = { [weak self] in self?.menu(ofRow: $0) }
        outline.offersActions = { [weak self] in self?.offersActions(atRow: $0) == true }
        outline.dragLeft = { [weak self] in self?.visitEnded() }
        outline.scaleChanged = { [weak self] in self?.displayScale = $0 }
        outline.watchPointer()

        outline.dataSource = self
        outline.delegate = self
        outline.target = self
        outline.action = #selector(clicked)
        outline.doubleAction = #selector(doubleClicked)

        scrollView.documentView = outline
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(scrolled),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
    }

    /// Lets go of the views when the outline is gone from SwiftUI.
    func close() {
        outline.dataSource = nil
        outline.delegate = nil
        cells = [:]
    }

    func box(_ id: ID) -> Box? {
        boxes[id]
    }

    func box(_ item: Any?) -> Box? {
        item as? Box
    }

    func id(of item: Any?) -> ID? {
        box(item)?.id
    }

    /// The view of an item's row, made the first time the row is shown.
    func cell(of box: Box) -> OutlineCell {
        if let cell = cells[box.id] {
            return cell
        }

        let look = OutlineRowLook(size: rowSize, displayScale: displayScale)
        look.iconMoved = { [weak self] in self?.placePopover() }

        let hosting = OutlineHostingView(rootView: root(of: box, look: look))
        let id = box.id

        // The row's height is the view's own; its width is the row's.
        hosting.sizingOptions = [.intrinsicContentSize]
        hosting.safeAreaRegions = []
        hosting.sizeChanged = { [weak self] in self?.sizeChanged(of: id) }

        let cell = OutlineCell(hosting: hosting, look: look) { [weak self, weak box] in
            box.map { self?.showMenu(of: $0) == true } ?? false
        }

        cells[box.id] = cell

        return cell
    }

    func root(of box: Box, look: OutlineRowLook) -> OutlineRowRoot<Row> {
        OutlineRowRoot(
            row: row(box.node.item),
            isHeader: box.node.kind == .header,
            look: look,
            actions: rowActions(of: box),
            isExpanded: box.node.isExpanded,
            toggle: { [weak self, weak box] in
                if let box {
                    self?.toggleSliding(box)
                }
            },
            access: box.node.isExpandable ? access(to: box) : nil
        )
    }

    /// The buttons of an item's row, or `nil` for one that has none now.
    private func rowActions(of box: Box) -> AnyView? {
        guard let rowActions, rowActions.isOffered(box.node.item) else {
            return nil
        }

        return rowActions.content(box.node.item)
    }

    /// Whether a row has buttons to show under the pointer.
    private func offersActions(atRow row: Int) -> Bool {
        guard let rowActions, let box = box(outline.item(atRow: row)) else {
            return false
        }

        return rowActions.isOffered(box.node.item)
    }

    private func access(to box: Box) -> OutlineRowAccess {
        OutlineRowAccess(
            toggle: { [weak self] in self?.toggle(box) },
            showMenu: actions.menu?.isOffered(box.id) == true ? { [weak self] in _ = self?.showMenu(of: box) } : nil
        )
    }
}
