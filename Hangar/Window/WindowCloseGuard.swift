//
//  WindowCloseGuard.swift
//  Hangar
//

import AppKit

/// Stands in front of a window's delegate to answer one question itself: may the window
/// close? Everything else the window tells or asks its delegate goes on to the delegate
/// it had, which is SwiftUI's.
///
/// `windowShouldClose` is asked on every way of closing a window that can be refused:
/// the red button, "Close" from a script, a window-manager tool that presses the button.
/// SwiftUI owns the delegate and offers no hook for it, so this takes its place and
/// passes the rest through.
final class WindowCloseGuard: NSObject, NSWindowDelegate {
    /// Decides whether the window may close now. Returning `false` keeps it open.
    var shouldClose: () -> Bool = { true }

    /// The delegate the window had before, which still gets everything else.
    ///
    /// `nonisolated(unsafe)`, because `responds(to:)` and `forwardingTarget(for:)`
    /// override methods of `NSObject` that belong to no actor, and so cannot read a
    /// property of the main actor. It is safe as long as both hold: it is written in
    /// `install` only, on the main actor, and AppKit asks a window's delegate what it
    /// responds to on the main thread.
    private nonisolated(unsafe) weak var original: (any NSWindowDelegate)?

    /// Takes the place of the window's delegate. Does nothing when it already has it.
    func install(on window: NSWindow) {
        guard window.delegate !== self else {
            return
        }

        original = window.delegate
        window.delegate = self
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard shouldClose() else {
            return false
        }

        return original?.windowShouldClose?(sender) ?? true
    }

    // The window asks its delegate which messages it takes when the delegate is set. The
    // guard takes its own and whatever the original delegate takes, and hands those on.

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || original?.responds(to: selector) == true
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
        guard let original, original.responds(to: selector) else {
            return super.forwardingTarget(for: selector)
        }

        return original
    }
}
