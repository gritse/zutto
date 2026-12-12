//
//  DistributedConfigReloadCenter.swift
//  Zutto
//

import Foundation

/// The system's distributed notifications, which reach every program of the person's.
final class DistributedConfigReloadCenter: ConfigReloadCenter {
    private let center = DistributedNotificationCenter.default()

    func observe(_ name: Notification.Name, handler: @escaping @MainActor (String) -> Void) -> any NSObjectProtocol {
        center.addObserver(forName: name, object: nil, queue: .main) { notification in
            guard let object = notification.object as? String else {
                return
            }

            MainActor.assumeIsolated {
                handler(object)
            }
        }
    }

    func stop(_ observer: any NSObjectProtocol) {
        center.removeObserver(observer)
    }

    func post(_ name: Notification.Name, object: String) {
        center.postNotificationName(name, object: object, userInfo: nil, deliverImmediately: true)
    }
}
