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
        guard let (machine, content) = state.message(in: payload), content.kind == .test else {
            return .banner
        }

        send(.push(.testArrived(machine)))

        return .bannerWithSound
    }
}
