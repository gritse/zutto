//
//  WindowKeyWatchView.swift
//  Zutto
//

import AppKit

/// An invisible view that says whether the window it sits in is the key window, the
/// one that takes the keyboard: when it comes into the window, and each time the window
/// becomes key or stops being it, as when a sheet or an alert of it, or another window,
/// takes the keyboard. A SwiftUI popover with a field leaves the window key. It also says
/// when the window goes to the Dock and when it comes back, and whether anything of it can be
/// seen.
final class WindowKeyWatchView: NSView {
    /// Told whether the window is key.
    var keyChanged: (Bool) -> Void = { _ in }

    /// Told whether the window is in the Dock.
    var minimized: (Bool) -> Void = { _ in }

    /// Told whether nothing of the window can be seen, as others cover it.
    var covered: (Bool) -> Void = { _ in }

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

        func tell(_ name: Notification.Name, _ told: @escaping (WindowKeyWatchView) -> Void) {
            observations.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if let self {
                        told(self)
                    }
                }
            })
        }

        tell(NSWindow.didBecomeKeyNotification) { $0.keyChanged(true) }
        tell(NSWindow.didResignKeyNotification) { $0.keyChanged(false) }
        tell(NSWindow.didMiniaturizeNotification) { $0.minimized(true) }
        tell(NSWindow.didDeminiaturizeNotification) { $0.minimized(false) }

        tell(NSWindow.didChangeOcclusionStateNotification) { $0.covered($0.isWindowCovered) }

        keyChanged(window.isKeyWindow)

        // macOS may bring it back into the Dock at launch.
        minimized(window.isMiniaturized)
        covered(isWindowCovered)
    }

    private var isWindowCovered: Bool {
        window.map { !$0.occlusionState.contains(.visible) } ?? true
    }

    private func stopWatching() {
        for observation in observations {
            NotificationCenter.default.removeObserver(observation)
        }

        observations = []
    }
}
