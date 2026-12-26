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

    /// How far in from either edge of its row a header begins for the pointer: as far as
    /// the header's arrow ends before the row's end.
    private static let headerPointerInset: CGFloat = 10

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

    /// Whether a row has buttons, which show while the pointer is on it.
    var offersActions: (Int) -> Bool = { _ in false }

    /// How far a folder's arrow is below where AppKit puts it.
    var arrowOffset: CGFloat = 0

    /// Called when a drag has left the outline or has ended.
    var dragLeft: () -> Void = {}

    /// Called with how many pixels a point has in the outline's window, when it has one and
    /// when that changes, as on another display.
    var scaleChanged: (CGFloat) -> Void = { _ in }

    /// Where the pointer is in the window, while that is the active one: a sidebar's `List`
    /// shows a header's arrow and buttons in no other, and the outline no row's. A test has a
    /// pointer of its own.
    lazy var pointer: () -> NSPoint? = { [weak self] in
        guard let window = self?.window, window.isKeyWindow || window.isMainWindow else {
            return nil
        }

        return window.mouseLocationOutsideOfEventStream
    }

    /// Whether the pointer is over the outline, as AppKit last said: not while another
    /// window is above it there.
    private var isPointerOver = false

    private lazy var pointerWatch = OutlinePointerWatch { [weak self] in self?.pointerMoved(isOver: $0) }

    /// The line AppKit shows between rows for a drop, a view it adds beside the rows.
    private weak var dropLine: NSView?

    /// The drag that is over the outline. Nothing shows under it: a folder that is dragged,
    /// say, had its buttons under the pointer when the drag began.
    private var visitor: (any NSDraggingInfo)? {
        didSet {
            if oldValue == nil, visitor != nil {
                followPointer()
            }
        }
    }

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

    /// Begins to follow the pointer, for the rows' buttons and the headers' arrows.
    func watchPointer() {
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect]

        addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: pointerWatch))
    }

    /// The pointer has moved over the outline, or has left it, for a window above it too.
    func pointerMoved(isOver: Bool) {
        isPointerOver = isOver
        followPointer()
    }

    /// Has the row the pointer is on show its buttons, a header its arrow too, and no other.
    ///
    /// It is the one place that decides this, by where the pointer is now, and it is asked
    /// whenever that may be on another row: the pointer moved, the rows scrolled, came,
    /// went or got another height, a drag came over them or ended, or the window is the active
    /// one or no more.
    func followPointer() {
        let point = pointerOnRows

        enumerateAvailableRowViews { rowView, row in
            self.follow(point, with: rowView, at: row)
        }
    }

    /// The same for one row, which AppKit has just made.
    func followPointer(with rowView: NSTableRowView, at row: Int) {
        follow(pointerOnRows, with: rowView, at: row)
    }

    /// Where the pointer is among the rows, or `nil` while no row shows anything: the
    /// pointer is elsewhere, the window is not the active one, or something is dragged
    /// over the rows.
    private var pointerOnRows: NSPoint? {
        guard isPointerOver, visitor == nil, let pointer = pointer() else {
            return nil
        }

        return convert(pointer, from: nil)
    }

    private func follow(_ point: NSPoint?, with rowView: NSTableRowView, at row: Int) {
        guard let rowView = rowView as? OutlineRowView else {
            return
        }

        rowView.isUnderPointer = point.map { isOnRow($0, row) } ?? false
    }

    /// Whether a point is on a row that has something to show there: on a header, or anywhere
    /// on a row that has buttons, which is where a click is the row's.
    private func isOnRow(_ point: NSPoint, _ row: Int) -> Bool {
        let place = rect(ofRow: row)

        guard place.contains(point) else {
            return false
        }

        return isHeader(row) ? place.insetBy(dx: Self.headerPointerInset, dy: 0).contains(point) : offersActions(row)
    }

    private func isHeader(_ row: Int) -> Bool {
        guard row >= 0, let item = item(atRow: row) else {
            return false
        }

        return delegate?.outlineView?(self, isGroupItem: item) == true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)

        for name in Self.activity {
            NotificationCenter.default.removeObserver(self, name: name, object: window)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard let window else {
            return
        }

        scaleChanged(window.backingScaleFactor)

        for name in Self.activity {
            NotificationCenter.default.addObserver(self, selector: #selector(windowActivityChanged), name: name, object: window)
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()

        if let window {
            scaleChanged(window.backingScaleFactor)
        }
    }

    /// What says that the window is the active one, or no more.
    private static let activity = [
        NSWindow.didBecomeKeyNotification,
        NSWindow.didResignKeyNotification,
        NSWindow.didBecomeMainNotification,
        NSWindow.didResignMainNotification,
    ]

    @objc private func windowActivityChanged() {
        followPointer()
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

    /// AppKit asks here for the arrow of a group's header, and gets one that shows nothing:
    /// the header's arrow is its row's own.
    override func makeView(withIdentifier identifier: NSUserInterfaceItemIdentifier, owner: Any?) -> NSView? {
        guard identifier == Self.showHideButtonIdentifier else {
            return super.makeView(withIdentifier: identifier, owner: owner)
        }

        return OutlineNoArrow()
    }

    override func frameOfOutlineCell(atRow row: Int) -> NSRect {
        let frame = super.frameOfOutlineCell(atRow: row)

        return isHeader(row) ? frame : frame.offsetBy(dx: 0, dy: arrowOffset)
    }

    /// A header has the same place whether its arrow and buttons show or not: they are in
    /// it, at its end.
    override func frameOfCell(atColumn column: Int, row: Int) -> NSRect {
        let frame = super.frameOfCell(atColumn: column, row: row)

        guard isHeader(row) else {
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
