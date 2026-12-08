//
//  FakeRetryTiming.swift
//  Hangar
//

/// Waits that end when a test says (`elapse`), and a wake the test plays (`wake`).
final class FakeRetryTiming: RetryTiming {
    var onWake: () -> Void = {}

    /// Every wait asked for, in order.
    private(set) var waits: [Duration] = []

    private var sleepers: [CheckedContinuation<Void, Never>] = []

    /// How many waits are under way.
    var waiting: Int {
        sleepers.count
    }

    func sleep(for wait: Duration) async throws {
        waits.append(wait)

        await withCheckedContinuation { continuation in
            sleepers.append(continuation)
        }

        try Task.checkCancellation()
    }

    /// Ends every wait under way.
    func elapse() {
        let ended = sleepers

        sleepers = []
        ended.forEach { $0.resume() }
    }

    /// Plays this Mac waking from sleep.
    func wake() {
        onWake()
    }
}
