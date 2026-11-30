//
//  WindowCloseGuardView.swift
//  Hangar
//

import AppKit

/// An invisible view that puts a `WindowCloseGuard` on the window it sits in, so that
/// `shouldClose` is asked before the window closes, however it is closed.
final class WindowCloseGuardView: NSView {
    var shouldClose: () -> Bool {
        get {
            closeGuard.shouldClose
        }
        set {
            closeGuard.shouldClose = newValue
        }
    }

    /// The window keeps its delegate weakly, so the view keeps the guard.
    private let closeGuard = WindowCloseGuard()

    /// Tells when SwiftUI gives the window a delegate again, which would drop the guard.
    ///
    /// AppKit does not promise that `delegate` can be observed. It can, because the
    /// delegate is set through its setter: `WindowCloseGuardTests` fails the day it cannot.
    private var delegateObservation: NSKeyValueObservation?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        delegateObservation = nil

        guard let window else {
            return
        }

        closeGuard.install(on: window)

        delegateObservation = window.observe(\.delegate) { [weak self] window, _ in
            MainActor.assumeIsolated {
                self?.closeGuard.install(on: window)
            }
        }
    }
}
