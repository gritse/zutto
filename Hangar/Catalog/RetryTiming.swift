//
//  RetryTiming.swift
//  Hangar
//

/// What the window's retries go by (`CatalogRetrying`): a wait, and this Mac waking
/// from sleep. The live one is `SystemRetryTiming`; a test hands in
/// `FakeRetryTiming`, whose waits end when the test says.
protocol RetryTiming: AnyObject {
    /// Called whenever this Mac wakes from sleep.
    var onWake: () -> Void { get set }

    /// Returns once the wait is over.
    ///
    /// - Throws: `CancellationError` when the task is cancelled first.
    func sleep(for wait: Duration) async throws
}
