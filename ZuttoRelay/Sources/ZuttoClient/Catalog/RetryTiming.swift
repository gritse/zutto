//
//  RetryTiming.swift
//  Zutto
//

/// What the catalogs' waits go by (`CatalogRetrying`, `CatalogHandler`), and the wait
/// of a window's tab that attaches again (`TabReattaching`): the time, a wait, and
/// this Mac waking from sleep. The live one is `SystemRetryTiming`; a test hands in
/// `FakeRetryTiming`, whose time moves and whose waits end when the test says.
public protocol RetryTiming: AnyObject {
    /// Called whenever this Mac wakes from sleep.
    var onWake: () -> Void { get set }

    /// The time now.
    var now: ContinuousClock.Instant { get }

    /// Returns once the wait is over.
    ///
    /// - Throws: `CancellationError` when the task is cancelled first.
    func sleep(for wait: Duration) async throws
}
