//
//  SystemRetryTiming.swift
//  Hangar
//

import AppKit

/// The catalogs' waits on the system's clock, and this Mac's wake as the workspace
/// tells it (`NSWorkspace.didWakeNotification`).
final class SystemRetryTiming: RetryTiming {
    var onWake: () -> Void = {}

    private var observer: (any NSObjectProtocol)?

    init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.onWake()
            }
        }
    }

    deinit {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    var now: ContinuousClock.Instant {
        .now
    }

    func sleep(for wait: Duration) async throws {
        try await Task.sleep(for: wait)
    }
}
