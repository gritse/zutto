//
//  OutlineScrollView.swift
//  SidebarOutline
//

import AppKit

/// The outline's scroll view. While a bar is below it and there are more rows further down,
/// a line is between the two, in its own last pixel, as SwiftUI's sidebar list has one.
final class OutlineScrollView: NSScrollView {
    var hasBarBelow = false {
        didSet {
            placeLine()
        }
    }

    let line = NSBox()

    init() {
        super.init(frame: .zero)

        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = .separatorColor
        line.isHidden = true
        addSubview(line)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func tile() {
        super.tile()
        placeLine()
    }

    /// AppKit calls it when the rows are scrolled, and when some come or go.
    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        placeLine()
    }

    private func placeLine() {
        let height = 1 / (window?.backingScaleFactor ?? 2)
        let end = documentView?.frame.maxY ?? 0

        line.isHidden = !hasBarBelow || end <= contentView.bounds.maxY
        line.frame = NSRect(x: 0, y: isFlipped ? bounds.maxY - height : 0, width: bounds.width, height: height)
    }
}
