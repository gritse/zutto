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

    /// What is dragged is the row's content alone, as in SwiftUI's list: AppKit's own image
    /// has a platter of glass under it.
    override var draggingImageComponents: [NSDraggingImageComponent] {
        guard let picture = hosted.bitmapImageRepForCachingDisplay(in: hosted.bounds) else {
            return super.draggingImageComponents
        }

        hosted.cacheDisplay(in: hosted.bounds, to: picture)

        let image = NSImage(size: hosted.bounds.size)
        let component = NSDraggingImageComponent(key: .icon)

        image.addRepresentation(picture)
        component.contents = image
        component.frame = hosted.frame

        return [component]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
