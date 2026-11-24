//
//  CloseButtonInterceptorView.swift
//  Hangar
//

import AppKit

/// An invisible view that takes over the red close button of the window it sits in,
/// so a click runs `action` instead of closing the window right away. It also reports
/// which window that is, so the window can be closed once the answer is yes.
final class CloseButtonInterceptorView: NSView {
    var action: () -> Void = {}

    /// Called with the window this view has joined, or `nil` when it has left one.
    var windowChanged: (NSWindow?) -> Void = { _ in }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        windowChanged(window)

        guard let button = window?.standardWindowButton(.closeButton) else {
            return
        }

        button.target = self
        button.action = #selector(closeButtonClicked)
    }

    @objc private func closeButtonClicked() {
        action()
    }
}
