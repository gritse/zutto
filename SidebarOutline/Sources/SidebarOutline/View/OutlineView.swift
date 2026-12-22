//
//  OutlineView.swift
//  SidebarOutline
//

import AppKit

/// The outline view, with the few answers AppKit asks of a subclass.
final class OutlineView: NSOutlineView {
    /// How far a group's header is from the leading and from the trailing edge, as in
    /// SwiftUI's sidebar list (measured on macOS 27.2). AppKit's own place for a group's
    /// cell is further in.
    private static let headerInsets = (leading: 14.0, trailing: 2.0)

    /// How far each level is indented, at every icon size.
    static let indentation: CGFloat = 12

    /// AppKit sets a step of its own when the sidebar's icon size changes.
    override var indentationPerLevel: CGFloat {
        get { super.indentationPerLevel }
        set { super.indentationPerLevel = Self.indentation }
    }

    /// The level of the item a drop between rows goes into, while there is one.
    ///
    /// AppKit places its drop line by this level when it adds the line, and it adds a new
    /// one only for another gap between rows. Below a folder's last row the gap is the
    /// same for the folder's end and for right after the folder, so the line is moved here.
    var dropLevel: Int? {
        didSet {
            guard let dropLevel, let dropLine, let oldValue, dropLevel != oldValue else {
                return
            }

            let shift = CGFloat(dropLevel - oldValue) * indentationPerLevel

            dropLine.frame.origin.x += shift
            dropLine.frame.size.width -= shift
            dropLine.needsDisplay = true
        }
    }

    /// The line AppKit shows between rows for a drop, a view it adds beside the rows.
    private weak var dropLine: NSView?

    /// The drag that is over the outline.
    private var visitor: (any NSDraggingInfo)?

    /// Whether the drag's place is being found anew, which may scroll the rows once more.
    private var isFindingDrop = false

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)

        if dropLevel != nil, !(subview is NSTableRowView) {
            dropLine = subview
        }
    }

    override func willRemoveSubview(_ subview: NSView) {
        super.willRemoveSubview(subview)

        if subview === dropLine {
            dropLine = nil
        }
    }

    // MARK: Drags

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        visitor = sender

        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        visitor = sender

        return super.draggingUpdated(sender)
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        visitor = nil
        super.draggingExited(sender)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        visitor = nil

        return super.performDragOperation(sender)
    }

    /// Finds the place under the pointer anew when the rows have moved under a drag, as they
    /// do while it rests at an edge. AppKit asks again only once the pointer moves, and shows
    /// the place it had till then, which scrolls away.
    func findDropAgain() {
        guard let visitor, !isFindingDrop else {
            return
        }

        isFindingDrop = true

        defer {
            isFindingDrop = false
        }

        super.draggingExited(visitor)
        _ = super.draggingEntered(visitor)
        _ = super.draggingUpdated(visitor)
    }

    // MARK: Places

    override func frameOfCell(atColumn column: Int, row: Int) -> NSRect {
        let frame = super.frameOfCell(atColumn: column, row: row)

        guard row >= 0, delegate?.outlineView?(self, isGroupItem: item(atRow: row) as Any) == true else {
            return frame
        }

        let row = rect(ofRow: row)

        return NSRect(
            x: row.minX + Self.headerInsets.leading,
            y: frame.minY,
            width: row.width - Self.headerInsets.leading - Self.headerInsets.trailing,
            height: frame.height
        )
    }

    /// A folder that a drag opened by resting on it stays open, as in SwiftUI's list.
    override func shouldCollapseAutoExpandedItems(forDeposited deposited: Bool) -> Bool {
        false
    }
}
