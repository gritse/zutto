//
//  OutlineHostingView.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// The view of AppKit's that a row's SwiftUI view is in. It tells when that view may want
/// another size, as when the sidebar's icon size changes, so that the outline can give the
/// row another height.
final class OutlineHostingView<Content: View>: NSHostingView<Content> {
    /// Called whenever SwiftUI says that the size the view wants may have changed, which
    /// is far more often than it has.
    var sizeChanged: () -> Void = {}

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()

        sizeChanged()
    }
}
