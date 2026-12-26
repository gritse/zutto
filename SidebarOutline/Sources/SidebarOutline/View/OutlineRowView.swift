//
//  OutlineRowView.swift
//  SidebarOutline
//

import AppKit

/// A row of the outline. It draws what AppKit draws, the selection and the drop
/// highlight, and tells the SwiftUI view in it how it is drawn, as a `List` tells its own.
final class OutlineRowView: NSTableRowView {
    /// Whether the pointer is on this row, so that its buttons show, and a header's arrow. The
    /// outline says so (`OutlineView.followPointer`), of a row that has something to show.
    var isUnderPointer = false {
        didSet {
            if isUnderPointer != oldValue {
                tellCell()
            }
        }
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

        tellCell()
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
        look.showsActions = isUnderPointer
    }
}
