//
//  OutlineRowView.swift
//  SidebarOutline
//

import AppKit

/// A row of the outline. It draws what AppKit draws, the selection and the drop
/// highlight, and tells the SwiftUI view in it how it is drawn, as a `List` tells its own.
final class OutlineRowView: NSTableRowView {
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

        tellCell()
    }

    /// Lays out the cell at this place in the outline.
    ///
    /// As the cells give the rows their heights, AppKit ties each cell to its row with
    /// constraints. When a row moves to another level it moves the cell but not the constraint,
    /// and the next layout puts the cell back at the level it came from.
    func pinCell(at place: NSRect) {
        guard let cell = subviews.first(where: { $0 is OutlineCell }) else {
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

    private func tellCell() {
        for case let cell as OutlineCell in subviews {
            cell.look.isSelected = isSelected
            cell.look.isEmphasized = isEmphasized
            cell.look.isDropTarget = isTargetForDropOperation
        }
    }
}
