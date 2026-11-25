//
//  MiddleClickView.swift
//  Hangar
//

import AppKit

/// An invisible view that reacts to middle-button clicks and lets every other event through
/// to whatever lies beneath it.
final class MiddleClickView: NSView {
    var action: () -> Void = {}

    /// Claims the point only while a middle-button event is being delivered.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent, Self.isMiddleClick(event) else {
            return nil
        }

        return super.hitTest(point)
    }

    /// Accepts the press without passing it on, so the matching release is delivered here too.
    override func otherMouseDown(with event: NSEvent) {}

    override func otherMouseUp(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)

        guard Self.isMiddleClick(event), bounds.contains(location) else {
            return
        }

        action()
    }

    private static func isMiddleClick(_ event: NSEvent) -> Bool {
        let isOtherButton = event.type == .otherMouseDown || event.type == .otherMouseUp

        return isOtherButton && event.buttonNumber == 2
    }
}
