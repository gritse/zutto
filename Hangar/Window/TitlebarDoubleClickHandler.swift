//
//  TitlebarDoubleClickHandler.swift
//  Hangar
//

import SwiftUI

/// Hosts a `TitlebarDoubleClickView`. SwiftUI offers no way to act on a double-click on the title bar.
struct TitlebarDoubleClickHandler: NSViewRepresentable {
    func makeNSView(context: Context) -> TitlebarDoubleClickView {
        TitlebarDoubleClickView()
    }

    func updateNSView(_ view: TitlebarDoubleClickView, context: Context) {}
}

extension View {
    /// Makes a double-click on the title bar of the enclosing window zoom it, minimize
    /// it, or do nothing, as System Settings asks, wherever on the title bar it lands.
    func titlebarDoubleClickFollowsSystemSettings() -> some View {
        background(TitlebarDoubleClickHandler())
    }
}
