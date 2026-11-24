//
//  CloseButtonInterceptorView.swift
//  Hangar
//

import AppKit

/// An invisible view that takes over the red close button of the window it sits in,
/// so a click runs `action` instead of closing the window right away.
final class CloseButtonInterceptorView: NSView {
    var action: () -> Void = {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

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
