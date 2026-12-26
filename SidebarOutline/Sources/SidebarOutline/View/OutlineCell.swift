//
//  OutlineCell.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// What an item's row shows: its SwiftUI view, which says how high the row is. An item
/// has one for as long as it is shown, so that the view keeps its state, also while its
/// row is scrolled away or its folder is collapsed.
final class OutlineCell: NSTableCellView {
    let hosted: NSView
    let look: OutlineRowLook

    /// Opens the row's menu, and says whether it has one.
    private let showMenu: () -> Bool

    /// The height the view wanted when it was last asked.
    private var measured: CGFloat?

    init(hosting hosted: NSView, look: OutlineRowLook, showMenu: @escaping () -> Bool) {
        self.hosted = hosted
        self.look = look
        self.showMenu = showMenu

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

    /// The height of the item's row: the one its view wants, whatever the row's width, asked
    /// once and again only when the view said that it may have changed (`measureAgain`). A
    /// view that is in no window says it too, which `fittingSize` does only after a layout.
    var height: CGFloat {
        if let measured {
            return measured
        }

        let height = max(1, hosted.intrinsicContentSize.height)

        measured = height

        return height
    }

    /// Asks the view for its height anew, and says whether it is another one.
    func measureAgain() -> Bool {
        let before = measured

        // A view that is in no window says its new size only after a layout.
        hosted.layoutSubtreeIfNeeded()
        measured = nil

        return height != before
    }

    /// What is dragged is the row's content alone, as in SwiftUI's list: AppKit's own image
    /// has a platter of glass under it. It is the row as it is without the pointer, which is on
    /// it when the drag begins: with its badge, and without its buttons.
    override var draggingImageComponents: [NSDraggingImageComponent] {
        let showsActions = look.showsActions

        look.showsActions = false
        hosted.layoutSubtreeIfNeeded()

        defer {
            look.showsActions = showsActions
        }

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

    /// VoiceOver's menu of the row is the row's. Without this it asks the outline for one,
    /// which is the selected row's.
    override func accessibilityPerformShowMenu() -> Bool {
        showMenu()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
