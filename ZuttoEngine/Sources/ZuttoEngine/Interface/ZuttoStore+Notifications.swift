//
//  ZuttoStore+Notifications.swift
//  ZuttoEngine
//

public import Foundation
internal import ZuttoPush

// Being told what happens on the machines while the app is closed. As with everything a screen asks, nothing here waits:
// what became of it is in `notifications`.
extension ZuttoStore {
    /// Turns them on or off. On, the person is asked whether the app may show any, unless they were before, and each
    /// machine is told as it is connected. Off, nothing is shown from that moment on, also without a network.
    public func turnNotifications(on: Bool) {
        guard !isDemo else {
            return
        }

        send(.push(.turn(on: on)))
    }

    /// What the person is told of beside a tab that needs them.
    public func notify(ofFailed: Bool, ofFinished: Bool) {
        send(.push(.tell(of: PushFile.standardStates + (ofFailed ? [PushFile.failed] : []) + (ofFinished ? [PushFile.finished] : []))))
    }

    /// Has this phone told by other rules. Each connected machine hears them at once and the others as they are connected,
    /// which `NotifyingMachine.rules` says; they are kept, but for the usual ones, which a later app may have others of.
    public func setNotificationRules(_ rules: NotificationRules) {
        send(.push(.rules(rules.shared)))
    }

    /// Has a machine hand out the last lines of what it wrote down of why phones were told, or were not:
    /// `Notifications.logs` has them then. One that is not connected, or goes before it answers, is asked once it is there,
    /// until the log is left (`leaveNotificationLog(from:)`).
    public func loadNotificationLog(from id: Machine.ID) {
        send(.push(.readLog(id)))
    }

    /// The log is on the screen no more: the machine is not asked for it again by itself.
    public func leaveNotificationLog(from id: Machine.ID) {
        send(.push(.leftLog(id)))
    }

    /// Has a machine send this phone a message, to see that one arrives. Nothing happens where it cannot
    /// (`NotifyingMachine.canTest`).
    public func testNotifications(from id: Machine.ID) {
        send(.push(.test(id)))
    }

    /// Apple gave the app its token for this phone, or `nil` when it gives none now: for the app's delegate, which alone is
    /// told.
    public func took(notificationToken token: Data?) {
        push.took(token: token)
    }

    /// A notification arrives while the app is in front: for the app's delegate, which asks what is shown of it.
    ///
    /// - Parameter payload: What it came with (`userInfo`).
    public func arrived(notification payload: [AnyHashable: Any]) -> NotificationShowing {
        let envelope = PushEnvelope(payload)

        if let (machine, content) = envelope.flatMap(state.message), content.kind == .test {
            send(.push(.testArrived(machine)))
        }

        return state.showing(of: envelope)
    }

    /// The person tapped a notification: for the app's delegate, and for the scene the app started with, where the system
    /// tells of the same tap first. What it leads to is in `notificationTarget` then.
    ///
    /// - Parameters:
    ///   - payload: What it came with (`userInfo`).
    ///   - date: When the notification arrived.
    public func tapped(notification payload: [AnyHashable: Any], from date: Date) {
        send(.push(.tapped(PushTap(envelope: PushEnvelope(payload), arrived: date))))
    }

    /// Whether a sheet is over the app's screens: a message about the open tab is shown then, as the person does not look
    /// at the tab. For whoever knows of every sheet.
    public func isUnderASheet(_ isUnder: Bool) {
        send(.push(.covered(isUnder)))
    }

    /// A screen shows what the notification led to.
    public func showedNotificationTarget() {
        send(.push(.showedTarget))
    }
}
