//
//  FakeConfigReloadCenter.swift
//  Zutto
//

import Foundation

/// Notifications in memory, for tests: a test delivers one with `deliver`, and reads
/// what was posted.
final class FakeConfigReloadCenter: ConfigReloadCenter {
    private var handlers: [(observer: NSObject, name: Notification.Name, handler: @MainActor (String) -> Void)] = []

    /// What was posted, in order.
    private(set) var posted: [(name: Notification.Name, object: String)] = []

    func observe(_ name: Notification.Name, handler: @escaping @MainActor (String) -> Void) -> any NSObjectProtocol {
        let observer = NSObject()

        handlers.append((observer, name, handler))

        return observer
    }

    func stop(_ observer: any NSObjectProtocol) {
        handlers.removeAll { $0.observer === observer }
    }

    func post(_ name: Notification.Name, object: String) {
        posted.append((name, object))
    }

    /// Hands a notification to every observer of its name, as another program's post.
    func deliver(_ name: Notification.Name, object: String) {
        for entry in handlers where entry.name == name {
            entry.handler(object)
        }
    }
}
