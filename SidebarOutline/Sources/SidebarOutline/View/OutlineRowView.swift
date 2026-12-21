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

    private func tellCell() {
        for case let cell as OutlineCell in subviews {
            cell.look.isSelected = isSelected
            cell.look.isEmphasized = isEmphasized
            cell.look.isDropTarget = isTargetForDropOperation
        }
    }
}
