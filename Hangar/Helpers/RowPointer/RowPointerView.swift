//
//  RowPointerView.swift
//  Hangar
//

import AppKit

/// An invisible view that follows the pointer over the list row it sits in: all of the
/// row, out to the edges of its highlight, where SwiftUI's `onHover` and an overlay only
/// cover what the row shows.
///
/// It tells when the pointer comes over the row and when it leaves, and when the row is
/// clicked with the middle mouse button.
final class RowPointerView: NSView {
    /// Gets `true` when the pointer comes over the row and `false` when it leaves.
    var hover: (Bool) -> Void = { _ in }

    var middleClick: () -> Void = {}

    private weak var trackedRow: NSTableRowView?
    private var trackingArea: NSTrackingArea?

    /// Watches for the middle button while the pointer is over the row.
    private var clickMonitor: Any?

    /// Lets every click through to whatever lies beneath it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        stopTracking()

        guard window != nil, let row = enclosingRow else {
            return
        }

        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )

        row.addTrackingArea(area)

        trackedRow = row
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hover(true)
        watchForMiddleClicks()
    }

    override func mouseExited(with event: NSEvent) {
        hover(false)
        stopWatchingForMiddleClicks()
    }

    /// The row of the list's table this view is somewhere inside.
    private var enclosingRow: NSTableRowView? {
        var view = superview

        while let current = view {
            if let row = current as? NSTableRowView {
                return row
            }

            view = current.superview
        }

        return nil
    }

    private func stopTracking() {
        stopWatchingForMiddleClicks()

        if let trackingArea {
            trackedRow?.removeTrackingArea(trackingArea)
        }

        trackedRow = nil
        trackingArea = nil
    }

    private func watchForMiddleClicks() {
        guard clickMonitor == nil else {
            return
        }

        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseUp) { [weak self] event in
            self?.middleButtonReleased(event)

            return event
        }
    }

    private func stopWatchingForMiddleClicks() {
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
        }

        clickMonitor = nil
    }

    private func middleButtonReleased(_ event: NSEvent) {
        guard event.buttonNumber == 2, event.window === window, let row = trackedRow else {
            return
        }

        let location = row.convert(event.locationInWindow, from: nil)

        guard row.bounds.contains(location) else {
            return
        }

        middleClick()
    }
}
