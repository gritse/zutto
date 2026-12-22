//
//  OutlineArrowWatch.swift
//  SidebarOutline
//

import AppKit

/// An invisible view inside the arrow of a header, which AppKit shows while the pointer is
/// on the header, and only in the active window. It tells when that is, so that the
/// header's own buttons come and go with the arrow.
final class OutlineArrowWatch: NSView {
    private let changed: () -> Void

    init(changed: @escaping () -> Void) {
        self.changed = changed

        super.init(frame: .zero)
    }

    override func viewDidHide() {
        super.viewDidHide()

        changed()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()

        changed()
    }

    /// Lets every click through to the arrow.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
