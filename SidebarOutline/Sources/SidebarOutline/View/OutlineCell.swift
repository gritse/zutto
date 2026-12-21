//
//  OutlineCell.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// What an item's row shows: its SwiftUI view, which gives the row its height. An item
/// has one for as long as it is shown, so that the view keeps its state, also while its
/// row is scrolled away or its folder is collapsed.
final class OutlineCell: NSTableCellView {
    let hosted: NSView
    let look: OutlineRowLook

    init(hosting hosted: NSView, look: OutlineRowLook) {
        self.hosted = hosted
        self.look = look

        super.init(frame: .zero)

        hosted.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hosted)

        NSLayoutConstraint.activate([
            hosted.leadingAnchor.constraint(equalTo: leadingAnchor),
            hosted.trailingAnchor.constraint(equalTo: trailingAnchor),
            hosted.topAnchor.constraint(equalTo: topAnchor),
            hosted.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
