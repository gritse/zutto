//
//  WindowSizing.swift
//  Hangar
//

import CoreGraphics

/// The sizes of the app's window: the one it opens at the first time, the smallest it
/// can be made, and where a window given a size of its own (`WindowGrid`) goes.
nonisolated enum WindowSizing {
    /// The window's content the first time it opens, while nothing is remembered: about
    /// Ghostty's 800 × 600 for the terminal, with the sidebar beside it.
    static let defaultContentSize = CGSize(width: 1000, height: 600)

    /// The smallest the window's content can be made, so that sheets and notes fit.
    static let minimumContentSize = CGSize(width: 480, height: 320)

    /// The size, made as large as the smallest the window can be where it is smaller.
    static func atLeastMinimum(_ size: CGSize) -> CGSize {
        CGSize(width: max(size.width, minimumContentSize.width), height: max(size.height, minimumContentSize.height))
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
