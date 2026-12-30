//
//  PlayedWorld+Notifications.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoPush

extension PlayedWorld {
    /// The person taps a notification that a tab needs them, sealed as its machine seals one:
    /// at once, or as soon as there are keys for that.
    func tapNotification(about tab: WorkspaceTab.ID) {
        guard let store else {
            return
        }

        guard store.state.push.shared.machines.contains(where: { $0.machine == tab.machine.rawValue }) else {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(10))

                if self?.store?.notifications.isOn == true {
                    self?.tapNotification(about: tab)
                }
            }

            return
        }

        if let payload = notification(about: tab) {
            store.tapped(notification: payload, from: .now)
        }
    }

    /// What a notification that a tab needs the person comes with; `nil` while there are no keys
    /// for its machine.
    func notification(about tab: WorkspaceTab.ID) -> [AnyHashable: Any]? {
        guard let keys = store?.state.push.shared.machines.first(where: { $0.machine == tab.machine.rawValue })?.keys,
              let body = try? PushContent(id: UUID().uuidString, at: 1, kind: .blocked, session: tab.session).sealed(for: keys.recipient)
        else {
            return nil
        }

        return ["v": 1, "s": keys.phone.uuidString, "m": body.base64URL]
    }
}
