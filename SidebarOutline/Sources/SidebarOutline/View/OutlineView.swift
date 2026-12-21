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
