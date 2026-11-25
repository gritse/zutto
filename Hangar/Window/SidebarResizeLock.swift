//
//  SidebarResizeLock.swift
//  Hangar
//

import SwiftUI

/// Hosts a `SidebarResizeLockView`. SwiftUI offers no way to keep a window resize from
/// collapsing the sidebar of a `NavigationSplitView`.
struct SidebarResizeLock: NSViewRepresentable {
    func makeNSView(context: Context) -> SidebarResizeLockView {
        SidebarResizeLockView()
    }

    func updateNSView(_ view: SidebarResizeLockView, context: Context) {}
}

extension View {
    /// Keeps resizing the window from collapsing the sidebar this view is the content of,
    /// so the sidebar shows or hides only when the person asks.
    func sidebarStaysThroughWindowResizes() -> some View {
        background(SidebarResizeLock())
    }
}
