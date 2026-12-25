//
//  SystemTiming.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// The system's time, which the engine's waits go by, as the shared library's do. A
/// test hands in time that moves when it says.
final class SystemTiming: RetryTiming {
    /// What follows the machines' agents sets it, and the store calls it when the
    /// phone's network changed under the app in front: a phone that slept left the
    /// app, which is its own return.
    var onWake: () -> Void = {}

    var now: ContinuousClock.Instant {
        .now
    }

    func sleep(for wait: Duration) async throws {
        try await Task.sleep(for: wait)
    }
}
