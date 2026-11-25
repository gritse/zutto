//
//  SidebarResizeLockView.swift
//  Hangar
//

import AppKit

/// An invisible view, placed inside a split view's sidebar, that keeps resizing the
/// window from collapsing that sidebar.
///
/// AppKit collapses a sidebar on its own when a resize leaves too little room, and opens
/// it again when the window grows. Leaving a filled or zoomed window does that even
/// though the window stays wide, and SwiftUI reports the collapse to the split view's
/// visibility binding as if the person had hidden the sidebar. With this view in place,
/// only the person shows or hides it.
final class SidebarResizeLockView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard window != nil else {
            return
        }

        for item in enclosingSplitViewController?.splitViewItems ?? [] where item.behavior == .sidebar {
            item.canCollapseFromWindowResize = false
        }
    }

    /// The split view controller whose sidebar this view is in, found through the
    /// responder chain, which passes from the sidebar's views to the controllers above them.
    private var enclosingSplitViewController: NSSplitViewController? {
        var responder = nextResponder

        while let current = responder {
            if let controller = current as? NSSplitViewController {
                return controller
            }

            responder = current.nextResponder
        }

        return nil
    }
}
