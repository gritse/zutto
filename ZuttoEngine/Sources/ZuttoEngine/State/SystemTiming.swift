//
//  SystemTiming.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// The system's time, which the engine's waits go by, as the shared library's do. A
/// test hands in time that moves when it says.
final class SystemTiming: RetryTiming {
    /// Nothing calls it yet: what follows the machines' agents sets it.
    var onWake: () -> Void = {}

    var now: ContinuousClock.Instant {
        .now
    }

    func sleep(for wait: Duration) async throws {
        try await Task.sleep(for: wait)
    }
}
