//
//  OutlineNoArrow.swift
//  SidebarOutline
//

import AppKit

/// What AppKit gets when it asks for the arrow it puts on a group's header: a button that
/// shows nothing, takes no click and is nothing to VoiceOver. AppKit shows and hides it by
/// where it takes the pointer to be, which is not always where the pointer is, and nothing
/// depends on that any more: a header's arrow is its row's own (`OutlineHeaderArrow`).
///
/// A header cannot do without AppKit's arrow altogether: an item that is not to show one
/// (`outlineView(_:shouldShowOutlineCellForItem:)`) is never collapsed either.
final class OutlineNoArrow: NSButton {
    init() {
        super.init(frame: .zero)

        identifier = NSOutlineView.showHideButtonIdentifier
        title = ""
        isBordered = false
        isTransparent = true
        refusesFirstResponder = true
        cell?.setAccessibilityElement(false)
    }

    /// Lets every click through to the header's row.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    /// A button says by itself that it is one, whatever it was told.
    override func isAccessibilityElement() -> Bool {
        false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
