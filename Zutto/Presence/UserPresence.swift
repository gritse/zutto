//
//  UserPresence.swift
//  Zutto
//

/// What tells whether somebody uses this Mac, and waits until it is looked at again. The app
/// asks the system (`SystemUserPresence`), and tests and previews play it
/// (`FakeUserPresence`).
protocol UserPresence: AnyObject {
    /// Receives what happens to this Mac.
    var onEvent: (PresenceEvent) -> Void { get set }

    /// Whether the waits have to end on time though nobody sees the app, where the system may
    /// slow them.
    var isOnTime: Bool { get set }

    /// What the system says now.
    func read() -> PresenceReading

    /// Returns once the time is over, in which the time asleep counts.
    ///
    /// - Throws: `CancellationError` when the task is cancelled first.
    func wait(for time: Duration) async throws
}
