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

        guard let keys = store.state.push.shared.machines.first(where: { $0.machine == tab.machine.rawValue })?.keys,
              let body = try? PushContent(id: UUID().uuidString, at: 1, kind: .blocked, session: tab.session).sealed(for: keys.recipient)
        else {
            return
        }

        store.tapped(notification: ["v": 1, "s": keys.phone.uuidString, "m": body.base64URL], from: .now)
    }
}
