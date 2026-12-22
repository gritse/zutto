//
//  OutlinePopoverPresenter.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// Shows the popover beside a row, and keeps it there while the rows change.
///
/// It is placed on the outline and not on the row: AppKit takes a row that moves out of the
/// window for a moment, which closes a `.popover` in the row and loses what was typed.
final class OutlinePopoverPresenter<ID: Hashable & Sendable>: NSObject, NSPopoverDelegate {
    private var popover: NSPopover?
    private var content: OutlinePopover<ID>?

    /// The item the popover is up for.
    private var id: ID?

    /// - Parameter frame: Where an item's row is in the outline, or `nil` when it has none,
    ///   which closes its popover.
    func show(_ content: OutlinePopover<ID>?, on outline: NSView, frame: (ID) -> NSRect?) {
        self.content = content

        guard let content, let wanted = content.item.wrappedValue, let place = frame(wanted), outline.window != nil else {
            popover?.close()

            return
        }

        if let popover, id == wanted {
            (popover.contentViewController as? NSHostingController<AnyView>)?.rootView = content.content(wanted)
            popover.positioningRect = place

            return
        }

        popover?.close()

        let new = NSPopover()

        new.behavior = .transient
        new.contentViewController = NSHostingController(rootView: content.content(wanted))
        new.delegate = self
        popover = new
        id = wanted
        new.show(relativeTo: place, of: outline, preferredEdge: .maxX)
    }

    func popoverDidClose(_ notification: Notification) {
        // One that made room for the next is not the one that is up.
        guard notification.object as? NSPopover === popover else {
            return
        }

        popover = nil

        if content?.item.wrappedValue == id {
            content?.item.wrappedValue = nil
        }

        id = nil
    }
}
