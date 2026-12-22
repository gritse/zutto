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
            let watch = OutlineArrowWatch { [weak self] in self?.tellCell() }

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
        look.showsActions = arrow?.isHidden == false
    }
}
