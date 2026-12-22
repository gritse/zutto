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

    /// Whether an item is collapsed or expanded now with everything in it, as a click with ⌥
    /// on its arrow does.
    private(set) var foldsWhatIsInside = false

    /// Makes the menu of a row, or of the empty space for -1.
    var menuOfRow: (Int) -> NSMenu? = { _ in nil }

    /// How far a folder's arrow is below where AppKit puts it.
    var arrowOffset: CGFloat = 0

    /// Called when a drag has left the outline or has ended.
    var dragLeft: () -> Void = {}

    /// Where the pointer is in the window; a test has one of its own.
    lazy var pointer: () -> NSPoint? = { [weak self] in self?.window?.mouseLocationOutsideOfEventStream }

    /// Whether the pointer is over the outline, and no drag is.
    var canShowArrows: Bool {
        isPointerOver && visitor == nil
    }

    private var isPointerOver = false

    private lazy var pointerWatch = OutlinePointerWatch { [weak self] in self?.pointerMoved(isOver: $0) }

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

        dragLeft()
    }

    /// AppKit's own outline has no such method, so there is no `super` to call
    /// (`IncomingTests` tells when it gets one).
    override func draggingEnded(_ sender: any NSDraggingInfo) {
        visitor = nil
        dragLeft()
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

    // MARK: Rows

    /// Begins to follow the pointer, for the headers' arrows and buttons.
    func watchPointer() {
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect]

        addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: pointerWatch))
    }

    /// The pointer has moved over the outline, or has left it, for a window above it too.
    func pointerMoved(isOver: Bool) {
        isPointerOver = isOver

        guard !isOver else {
            followPointer()

            return
        }

        enumerateAvailableRowViews { rowView, _ in
            (rowView as? OutlineRowView)?.hideArrow()
        }
    }

    /// Has the arrow of each header shown or hidden by where the pointer is.
    func followPointer() {
        enumerateAvailableRowViews { rowView, _ in
            (rowView as? OutlineRowView)?.followPointer()
        }
    }

    /// AppKit draws its ring around the row only for a menu that is the outline's own.
    override func menu(for event: NSEvent) -> NSMenu? {
        menu = menuOfRow(row(at: convert(event.locationInWindow, from: nil)))

        return super.menu(for: event)
    }

    /// Opens the menu of an item's row as a right click in the row's middle does.
    ///
    /// Not now, as whoever asked waits for the answer until the menu closes; and not in a
    /// task, as no other one on the main actor would run until then. Rows may have come or
    /// gone by the time it opens, so it finds the item's row then.
    func showMenu(ofItem item: Any) {
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                if let click = self.rightClick(onItem: item) {
                    self.rightMouseDown(with: click)
                }
            }
        }
    }

    private func rightClick(onItem item: Any) -> NSEvent? {
        let row = row(forItem: item)

        guard row >= 0, let window else {
            return nil
        }

        let place = rect(ofRow: row)

        return NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: convert(NSPoint(x: place.midX, y: place.midY), to: nil),
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )
    }

    override func expandItem(_ item: Any?, expandChildren: Bool) {
        let before = foldsWhatIsInside

        foldsWhatIsInside = expandChildren
        super.expandItem(item, expandChildren: expandChildren)
        foldsWhatIsInside = before
    }

    override func collapseItem(_ item: Any?, collapseChildren: Bool) {
        let before = foldsWhatIsInside

        foldsWhatIsInside = collapseChildren
        super.collapseItem(item, collapseChildren: collapseChildren)
        foldsWhatIsInside = before
    }

    override func frameOfOutlineCell(atRow row: Int) -> NSRect {
        let frame = super.frameOfOutlineCell(atRow: row)
        let isHeader = item(atRow: row).map { delegate?.outlineView?(self, isGroupItem: $0) } == true

        return isHeader ? frame : frame.offsetBy(dx: 0, dy: arrowOffset)
    }

    override func frameOfCell(atColumn column: Int, row: Int) -> NSRect {
        let frame = super.frameOfCell(atColumn: column, row: row)

        guard row >= 0, delegate?.outlineView?(self, isGroupItem: item(atRow: row) as Any) == true else {
            return frame
        }

        // Up to the arrow while there is one, with the header's buttons before it.
        let arrow = (rowView(atRow: row, makeIfNecessary: false) as? OutlineRowView)?.shownArrow
        let row = rect(ofRow: row)
        let end = arrow?.frame.minX ?? row.width - Self.headerInsets.trailing

        return NSRect(
            x: row.minX + Self.headerInsets.leading,
            y: frame.minY,
            width: end - Self.headerInsets.leading,
            height: frame.height
        )
    }

    /// A folder that a drag opened by resting on it stays open, as in SwiftUI's list.
    override func shouldCollapseAutoExpandedItems(forDeposited deposited: Bool) -> Bool {
        false
    }
}
