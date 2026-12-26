//
//  OutlineCoordinator.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// Keeps an outline view showing the nodes it is handed, and says what the person does in
/// it. What AppKit asks is here, as a generic class can answer it only in its own body;
/// what is answered is in the extensions.
final class OutlineCoordinator<Item: Identifiable, Row: View>: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate
where Item.ID: Sendable {
    typealias ID = Item.ID
    typealias Box = OutlineBox<Item>

    let scrollView = OutlineScrollView()
    let outline = OutlineView()
    let popoverPlace: OutlinePopoverPlace<ID>

    var row: (Item) -> Row
    var actions = OutlineActions<ID>()
    var rowActions: OutlineRowActions<Item>?

    /// The sidebar's icon size from System Settings, which the rows follow.
    var rowSize = SidebarRowSize.medium {
        didSet {
            outline.arrowOffset = OutlineRowMetrics(rowSize).arrowOffset

            for (id, cell) in cells where cell.look.size != rowSize {
                cell.look.size = rowSize
                // A view that is in no row now does not say that it wants another size.
                sizeChanged(of: id)
            }
        }
    }

    /// How many pixels a point has where the outline is shown, which the rows are told.
    var displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2 {
        didSet {
            for (id, cell) in cells where cell.look.displayScale != displayScale {
                cell.look.displayScale = displayScale
                sizeChanged(of: id)
            }
        }
    }

    /// Writes the selection the person made.
    var select: (ID) -> Void = { _ in }

    /// What the outline shows, as it shows it: each step of an update changes both.
    var tree = OutlineTree<ID>()
    var boxes: [ID: Box] = [:]
    var cells: [ID: OutlineCell] = [:]

    /// The selected item as it was handed, which has no row while its folder is collapsed.
    var selection: ID?

    /// Whether the outline is being changed to what it was handed: what AppKit reports
    /// meanwhile is not the person's doing.
    var isApplying = false

    /// The item the person collapses or expands, while AppKit does so with what is in it.
    var folding: ID?

    /// The items being dragged, from this outline.
    var dragged: [ID] = []

    /// Where the drag lands if it ends now.
    var target: OutlinePlace<ID>?

    /// Whether something dragged from elsewhere is over the outline.
    var isVisited = false

    /// The item whose row is highlighted for that drag, which takes what is dropped.
    var taker: ID?

    /// What to show once the drag has ended, or has left.
    var waiting: OutlineWaiting<Item>?

    /// The items whose views said that they may want another height, until they are asked.
    var resized: Set<ID> = []

    init(popoverPlace: OutlinePopoverPlace<ID> = OutlinePopoverPlace(), row: @escaping (Item) -> Row) {
        self.popoverPlace = popoverPlace
        self.row = row

        super.init()

        setUp()
    }

    // MARK: Data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        tree.children(of: id(of: item)).count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        box(tree.children(of: id(of: item))[index]) as Any
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        box(item)?.node.isExpandable ?? false
    }

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        pasteboardItem(for: item)
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        draggingSession session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint,
        forItems draggedItems: [Any]
    ) {
        dragBegan(draggedItems)
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        draggingSession session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        dragEnded()
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        validateDrop info: any NSDraggingInfo,
        proposedItem item: Any?,
        proposedChildIndex index: Int
    ) -> NSDragOperation {
        isOwn(info) ? validateDrop(info, onto: item, at: index) : validateIncoming(info)
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: any NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
        isOwn(info) ? acceptDrop(info) : acceptIncoming(info)
    }

    // MARK: Delegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        box(item).map(cell)
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        OutlineRowView()
    }

    func outlineView(_ outlineView: NSOutlineView, didAdd rowView: NSTableRowView, forRow row: Int) {
        outline.followPointer(with: rowView, at: row)
    }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        box(item).map(cell)?.height ?? outlineView.rowHeight
    }

    func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        box(item)?.node.kind == .header
    }

    func outlineView(_ outlineView: NSOutlineView, selectionIndexesForProposedSelection proposed: IndexSet) -> IndexSet {
        selection(for: proposed)
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        selectionChanged()
    }

    func outlineView(_ outlineView: NSOutlineView, shouldExpandItem item: Any) -> Bool {
        canOpen(item)
    }

    func outlineViewItemWillExpand(_ notification: Notification) {
        willFold(notification)
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        didFold(notification, isExpanded: true)
    }

    func outlineViewItemWillCollapse(_ notification: Notification) {
        willFold(notification)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        didFold(notification, isExpanded: false)
    }

    // MARK: Clicks

    @objc func clicked() {
        toggleClickedRow()
    }

    @objc func doubleClicked() {
        reportDoubleClick()
    }

    @objc func scrolled() {
        outline.findDropAgain()
        outline.followPointer()
        placePopover()
    }
}
