//
//  WindowSizing.swift
//  Zutto
//

import CoreGraphics

/// The sizes of the app's window: the one it opens at the first time, the smallest it
/// can be made, and where a window given a size of its own (`WindowGrid`) goes. Sizes
/// are of the window's content under the title bar.
nonisolated enum WindowSizing {
    /// The window's content under the title bar the first time it opens, while nothing is
    /// remembered: a little less than Ghostty’s 800 × 600 for the terminal, with the sidebar
    /// beside it.
    static let defaultContentSize = CGSize(width: 1000, height: 600)

    /// The smallest the window's content under the title bar can be made, so that sheets
    /// and notes fit.
    static let minimumContentSize = CGSize(width: 480, height: 320)

    /// How tall the title bar is without a toolbar. The window's content runs under it,
    /// and SwiftUI's default size counts it, where the root view's minimum does not.
    static let titleBarHeight: CGFloat = 32

    /// The size the scene opens at the first time, title bar included.
    static let defaultSceneSize = CGSize(width: defaultContentSize.width, height: defaultContentSize.height + titleBarHeight)

    /// The size, made as large as the smallest the window can be where it is smaller, and
    /// rounded up to whole points, so that rounding costs the terminal no column or row.
    ///
    /// - Parameter titleBar: How much of the size is the title bar's, which the minimum
    ///   does not count.
    static func atLeastMinimum(_ size: CGSize, titleBar: CGFloat) -> CGSize {
        CGSize(
            width: ceil(max(size.width, minimumContentSize.width)),
            height: ceil(max(size.height, minimumContentSize.height + titleBar))
        )
    }

    /// Where a window that is given this size goes: its top-left corner stays where it
    /// is, as far as the screen's visible frame allows. A window larger than that frame
    /// is made as large as it.
    static func frame(size: CGSize, keepingTopLeftOf current: CGRect, in visible: CGRect) -> CGRect {
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        let x = min(max(current.minX, visible.minX), visible.maxX - width)
        let top = min(max(current.maxY, visible.minY + height), visible.maxY)

        return CGRect(x: x, y: top - height, width: width, height: height)
    }
}
