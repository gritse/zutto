//
//  OutlinePointerWatch.swift
//  SidebarOutline
//

import AppKit

/// Told by AppKit of each move of the pointer over the outline, and of its leaving. It is not
/// the outline itself, which takes such events for its own tracking of the rows.
final class OutlinePointerWatch: NSResponder {
    /// Handed whether the pointer is over the outline.
    private let moved: (Bool) -> Void

    init(moved: @escaping (Bool) -> Void) {
        self.moved = moved

        super.init()
    }

    override func mouseEntered(with event: NSEvent) {
        moved(true)
    }

    override func mouseMoved(with event: NSEvent) {
        moved(true)
    }

    override func mouseExited(with event: NSEvent) {
        moved(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
