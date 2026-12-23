//
//  OtherWindowWatch.swift
//  Zutto
//

import AppKit

/// Says when a window that is neither Zutto's own nor the settings takes the keyboard, and
/// when it closes. Those two say so themselves (`WindowKeyWatchView`).
final class OtherWindowWatch {
    private var observations: [any NSObjectProtocol] = []

    /// The one that took the keyboard last.
    private weak var front: NSWindow?

    /// - Parameter changed: Told whether such a window is in front now.
    init(changed: @escaping (Bool) -> Void) {
        observe(NSWindow.didBecomeKeyNotification) { [weak self] window in
            if window.isAnotherOne {
                self?.front = window
                changed(true)
            }
        }

        observe(NSWindow.willCloseNotification) { [weak self] window in
            if window === self?.front {
                self?.front = nil
                changed(false)
            }
        }
    }

    deinit {
        for observation in observations {
            NotificationCenter.default.removeObserver(observation)
        }
    }

    private func observe(_ name: Notification.Name, _ happened: @escaping (NSWindow) -> Void) {
        observations.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { notification in
            MainActor.assumeIsolated {
                if let window = notification.object as? NSWindow {
                    happened(window)
                }
            }
        })
    }
}
