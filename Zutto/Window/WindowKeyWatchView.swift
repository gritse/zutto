//
//  WindowKeyWatchView.swift
//  Zutto
//

import AppKit

/// An invisible view that says whether the window it sits in is the key window, the
/// one that takes the keyboard: when it comes into the window, and each time the window
/// becomes key or stops being it, as when a sheet or an alert of it, or another window,
/// takes the keyboard. A SwiftUI popover with a field leaves the window key.
final class WindowKeyWatchView: NSView {
    /// Told whether the window is key.
    var keyChanged: (Bool) -> Void = { _ in }

    private var observations: [any NSObjectProtocol] = []

    deinit {
        for observation in observations {
            NotificationCenter.default.removeObserver(observation)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        stopWatching()

        guard let window else {
            return
        }

        let center = NotificationCenter.default

        for (name, isKey) in [(NSWindow.didBecomeKeyNotification, true), (NSWindow.didResignKeyNotification, false)] {
            let observation = center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.keyChanged(isKey)
                }
            }

            observations.append(observation)
        }

        keyChanged(window.isKeyWindow)
    }

    private func stopWatching() {
        for observation in observations {
            NotificationCenter.default.removeObserver(observation)
        }

        observations = []
    }
}
