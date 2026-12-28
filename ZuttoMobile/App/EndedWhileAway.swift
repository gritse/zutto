//
//  EndedWhileAway.swift
//  Zutto
//

#if DEBUG

import UIKit

/// Has the app ended a moment after it was left, as iOS ends one that it needs the room of: for
/// a UI test of what the next run finds. A test that ends it from outside does what a person does
/// in the app switcher, and the system then forgets what was open.
enum EndedWhileAway {
    static func begin() {
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                _ = UIApplication.shared.beginBackgroundTask()

                Task {
                    // The system keeps what was open as the app is left.
                    try? await Task.sleep(for: .seconds(3))
                    kill(getpid(), SIGKILL)
                }
            }
        }
    }
}

#endif
