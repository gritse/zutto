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
    static let tolerance = Duration.seconds(1)

    private static let events: [(NSNotification.Name, PresenceEvent)] = [
        (NSWorkspace.willSleepNotification, .willSleep),
        (NSWorkspace.didWakeNotification, .woke),
        (NSWorkspace.screensDidSleepNotification, .screensSlept),
        (NSWorkspace.screensDidWakeNotification, .screensWoke),
    ]

    var onEvent: (PresenceEvent) -> Void = { _ in }

    private let meter = SleepMeter()
    private var observers: [any NSObjectProtocol] = []

    /// What keeps the system from slowing the app's waits, while `isOnTime`.
    private var activity: (any NSObjectProtocol)?

    /// The observers return at once: the system waits for them before it sleeps.
    init() {
        observers = Self.events.map { name, event in
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.onEvent(event)
                }
            }
        }
    }

    deinit {
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }

        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
    }

    /// macOS may slow the timers of an app that nobody sees (App Nap). How much was not to be
    /// seen on a virtual Mac, which said that it did and ended every wait on time, so the app
    /// asks it not to. The activity lets the Mac sleep when it is not used, and the screen go
    /// dark: neither `idleSystemSleepDisabled` nor `idleDisplaySleepDisabled` is in it.
    var isOnTime: Bool {
        get {
            activity != nil
        }
        set {
            if newValue, activity == nil {
                activity = ProcessInfo.processInfo.beginActivity(
                    options: .userInitiatedAllowingIdleSystemSleep,
                    reason: "Telling Zutto's agents that somebody is at this Mac"
                )
            } else if !newValue, let activity {
                ProcessInfo.processInfo.endActivity(activity)
                self.activity = nil
            }
        }
    }

    /// Of this login session: input at the Mac while another user is in front, or at the login
    /// window, is not this person's; input that comes through Screen Sharing is.
    func read() -> PresenceReading {
        let seconds = Self.anyInput.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) } ?? .infinity
        let times = meter.read()

        return PresenceReading(
            sinceInput: .seconds(seconds.isFinite ? min(max(seconds, 0), 1e9) : 1e9),
            awake: times.awake,
            asleep: times.asleep
        )
    }

    func wait(for time: Duration) async throws {
        try await Task.sleep(for: time, tolerance: Self.tolerance)
    }
}
