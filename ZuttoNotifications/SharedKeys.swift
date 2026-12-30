//
//  SharedKeys.swift
//  ZuttoNotifications
//

import ZuttoPush

/// The keychain item with the keys of the machines, which the app writes and this extension
/// only reads. The access group it lies in is the only one of the app's that this extension is
/// in: this phone's key for logging in to the machines is out of its reach.
enum SharedKeys {
    /// What the item says, or `nil` when it is not handed out, as before the phone was
    /// unlocked for the first time since it started.
    static func read() -> PushShared? {
        SharedItem(account: PushShared.account)?.read().flatMap(PushShared.init(reading:))
    }
}
