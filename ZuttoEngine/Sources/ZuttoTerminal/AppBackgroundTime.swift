//
//  AppBackgroundTime.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import UIKit
internal import ZuttoEngine

/// The time the system gives the app after it was left, as UIKit asks for it: a
/// background task, begun when the engine lets go of its connections and ended when
/// they are closed.
final class AppBackgroundTime: BackgroundTiming {
    private var task = UIBackgroundTaskIdentifier.invalid

    func begin(whenItEnds: @escaping () -> Void) {
        guard task == .invalid else {
            return
        }

        task = UIApplication.shared.beginBackgroundTask(withName: "Zutto lets go of its machines") {
            MainActor.assumeIsolated {
                whenItEnds()
            }
        }
    }

    func end() {
        guard task != .invalid else {
            return
        }

        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

#endif
