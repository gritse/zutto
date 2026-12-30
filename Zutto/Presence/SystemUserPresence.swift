//
//  SystemUserPresence.swift
//  Zutto
//

import AppKit
import ZuttoRelay

/// Asks the system when the last input was, which needs no permission: it says when, and not
/// what.
final class SystemUserPresence: UserPresence {
    /// `kCGAnyInputEventType`, which Swift does not have by its name: a key, the mouse, the
    /// trackpad, a tablet.
    private static let anyInput = CGEventType(rawValue: ~0)

    /// How much later than asked a wait may end. Without one the system chooses, and a wait of
    /// a minute can take some seconds more, as an agent's did.
    private static let tolerance = Duration.seconds(1)

    var onWake: () -> Void = {}

    private let meter = SleepMeter()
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

    /// Of this login session: input at the Mac while another user is in front, or at the login
    /// window, is not this person's; input that comes through Screen Sharing is.
    func read() -> PresenceReading {
        let seconds = Self.anyInput.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) } ?? .infinity

        return PresenceReading(
            sinceInput: .seconds(seconds.isFinite ? min(max(seconds, 0), 1e9) : 1e9),
            awake: meter.awake,
            asleep: meter.asleep
        )
    }

    func wait(for time: Duration) async throws {
        try await Task.sleep(for: time, tolerance: Self.tolerance)
    }
}
