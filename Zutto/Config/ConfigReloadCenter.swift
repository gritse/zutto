//
//  ConfigReloadCenter.swift
//  Zutto
//

import Foundation

/// Where the app hears `zutto reload` and answers it (`ConfigReloadSignal`): the
/// system's distributed notifications, or a fake in tests, which post nothing to other
/// programs.
protocol ConfigReloadCenter {
    /// Calls `handler` on the main actor with the object of each notification of
    /// this name, until the observer that is returned is handed to `stop`.
    func observe(_ name: Notification.Name, handler: @escaping @MainActor (String) -> Void) -> any NSObjectProtocol

    /// Stops an observer `observe` returned.
    func stop(_ observer: any NSObjectProtocol)

    /// Posts a notification with this object, delivered at once also to a program
    /// whose notifications are held back while it is in the background.
    func post(_ name: Notification.Name, object: String)
}
