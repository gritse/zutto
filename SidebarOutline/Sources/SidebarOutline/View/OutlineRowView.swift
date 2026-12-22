//
//  OutlineRowView.swift
//  SidebarOutline
//

import AppKit

/// A row of the outline. It draws what AppKit draws, the selection and the drop
/// highlight, and tells the SwiftUI view in it how it is drawn, as a `List` tells its own.
final class OutlineRowView: NSTableRowView {
    /// The arrow of a header, which AppKit hides while the pointer is elsewhere.
    private weak var arrow: NSView?

    /// Tells when that is.
    private weak var arrowWatch: NSView?

    /// The arrow of a header while it is shown.
    var shownArrow: NSView? {
        arrow?.isHidden == false ? arrow : nil
    }

    override var isSelected: Bool {
        didSet { tellCell() }
    }

    override var isEmphasized: Bool {
        didSet { tellCell() }
    }

    override var isTargetForDropOperation: Bool {
        didSet { tellCell() }
    }

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)

        if subview.identifier == NSOutlineView.showHideButtonIdentifier {
            let watch = OutlineArrowWatch { [weak self] in self?.arrowChanged() }

            arrow = subview
            arrowWatch = watch
            subview.addSubview(watch)
        }

        tellCell()
    }

    override func willRemoveSubview(_ subview: NSView) {
        super.willRemoveSubview(subview)

        if subview === arrow {
            arrowWatch?.removeFromSuperview()
            arrow = nil
            tellCell()
        }
    }

    /// Hides the header's arrow when the pointer is not on the header, up to the arrow's end.
    ///
    /// AppKit shows it for a pointer that has gone, too: it hears that one came to the header
    /// only when a drag that passed over it has ended, and when the rows change it takes a
    /// pointer beside the arrow for one on the header. Nothing hides the arrow then, as the
    /// pointer does not leave.
    func hideArrowLeftBehind() {
        guard let arrow = shownArrow, let outline = superview as? OutlineView, let pointer = outline.pointer() else {
            return
        }

        let header = bounds.insetBy(dx: bounds.maxX - arrow.frame.maxX, dy: 0)

        if !header.contains(convert(pointer, from: nil)) {
            arrow.isHidden = true
        }
    }

    /// Has the header's buttons come and go with the arrow, and the header end before it.
    private func arrowChanged() {
        hideArrowLeftBehind()
        tellCell()

        if let outline = superview as? OutlineView, outline.row(for: self) >= 0 {
            pinCell(at: outline.frameOfCell(atColumn: 0, row: outline.row(for: self)))
        }
    }

    /// Lays out the cell at this place in the outline.
    ///
    /// As the cells give the rows their heights, AppKit ties each cell to its row with
    /// constraints. When a row moves to another level it moves the cell but not the constraint,
    /// and the next layout puts the cell back at the level it came from.
    func pinCell(at place: NSRect) {
        guard let cell else {
            return
        }

        for pin in constraints + cell.constraints where pin.firstItem === cell {
            switch pin.firstAttribute {
            case .left, .leading: pin.constant = place.minX
            case .width: pin.constant = place.width
            default: break
            }
        }
    }

    /// Puts a folder's arrow at this place in the outline. AppKit leaves it where it was
    /// when the row moves to another level.
    func placeArrow(at place: NSRect) {
        let arrow = subviews.first { $0.identifier == NSOutlineView.disclosureButtonIdentifier }

        arrow?.frame.origin.x = place.minX
    }

    private var cell: OutlineCell? {
        subviews.lazy.compactMap { $0 as? OutlineCell }.first
    }

    private func tellCell() {
        guard let look = cell?.look else {
            return
        }

        look.isSelected = isSelected
        look.isEmphasized = isEmphasized
        look.isDropTarget = isTargetForDropOperation
        look.showsActions = shownArrow != nil
    }
}
