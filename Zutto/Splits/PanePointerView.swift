//
//  PanePointerView.swift
//  Zutto
//

import AppKit

/// An invisible view over a pane that says when the pointer moves over it, as AppKit
/// tells it with `mouseMoved` alone: not when a menu closes over it or the pane comes
/// under a pointer that rests, and not while a button is down, so that a selection
/// dragged across panes keeps its pane. It takes no click, and only in the key window.
final class PanePointerView: NSView {
    /// Called when the pointer moves to another place over the pane.
    var moved: () -> Void = {}

    private var track = PointerTrack()

    override init(frame: NSRect) {
        super.init(frame: frame)

        // Follows the view's visible rect by itself, as Ghostty's surface does.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func mouseMoved(with event: NSEvent) {
        if track.moved(to: event.locationInWindow) {
            moved()
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
