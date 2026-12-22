//
//  OutlineCoordinator.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// Keeps an outline view showing the nodes it is handed, and says what the person does in
/// it. What AppKit asks is here, as a generic class can answer it only in its own body;
/// what is answered is in the extensions.
public final class OutlineCoordinator<Item: Identifiable, Row: View>: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate
where Item.ID: Sendable {
    typealias ID = Item.ID
    typealias Box = OutlineBox<Item>

    let scrollView = NSScrollView()
    let outline = OutlineView()
    let popover = OutlinePopoverPresenter<ID>()

    var row: (Item) -> Row
    var actions = OutlineActions<ID>()

    /// The sidebar's icon size from System Settings, which the rows follow.
    var rowSize = SidebarRowSize.medium {
        didSet {
            for cell in cells.values where cell.look.size != rowSize {
                cell.look.size = rowSize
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

    /// The items being dragged, from this outline.
    var dragged: [ID] = []

    /// Where the drag lands if it ends now.
    var target: OutlinePlace<ID>?

    /// What to show once the drag has ended.
    var waiting: OutlineWaiting<Item>?

    init(row: @escaping (Item) -> Row) {
        self.row = row

        super.init()

        setUp()
    }

    // MARK: Data source

    public func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        tree.children(of: id(of: item)).count
    }

    public func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        box(tree.children(of: id(of: item))[index]) as Any
    }

    public func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        box(item)?.node.isExpandable ?? false
    }

    public func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        pasteboardItem(for: item)
    }

    public func outlineView(
        _ outlineView: NSOutlineView,
        draggingSession session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint,
        forItems draggedItems: [Any]
    ) {
        dragBegan(draggedItems)
    }

    public func outlineView(
        _ outlineView: NSOutlineView,
        draggingSession session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        dragEnded()
    }

    public func outlineView(
        _ outlineView: NSOutlineView,
        validateDrop info: any NSDraggingInfo,
        proposedItem item: Any?,
        proposedChildIndex index: Int
    ) -> NSDragOperation {
        validateDrop(info, onto: item, at: index)
    }

    public func outlineView(_ outlineView: NSOutlineView, acceptDrop info: any NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
        acceptDrop(info)
    }

    // MARK: Delegate

    public func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        box(item).map(cell)
    }

    public func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        OutlineRowView()
    }

    public func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        box(item)?.node.kind == .header
    }

    public func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        box(item)?.node.isSelectable ?? false
    }

    public func outlineViewSelectionDidChange(_ notification: Notification) {
        selectionChanged()
    }

    public func outlineViewItemDidExpand(_ notification: Notification) {
        expansionChanged(notification, isExpanded: true)
    }

    public func outlineViewItemDidCollapse(_ notification: Notification) {
        expansionChanged(notification, isExpanded: false)
    }

    // MARK: Clicks

    @objc func clicked() {
        toggleClickedRow()
    }

    @objc func doubleClicked() {
        reportDoubleClick()
    }
}
