//
//  UserPresence.swift
//  Zutto
//

/// What tells whether somebody uses this Mac, and waits until it is looked at again. The app
/// asks the system (`SystemUserPresence`), and tests and previews play it
/// (`FakeUserPresence`).
protocol UserPresence: AnyObject {
    /// Called when this Mac woke from a sleep.
    var onWake: () -> Void { get set }

    /// What the system says now.
    func read() -> PresenceReading

    /// Returns once the time is over, in which the time asleep counts.
    ///
    /// - Throws: `CancellationError` when the task is cancelled first.
    func wait(for time: Duration) async throws
}
