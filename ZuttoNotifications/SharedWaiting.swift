//
//  SharedWaiting.swift
//  ZuttoNotifications
//

import ZuttoPush

/// The keychain item with how many tabs need the person on each machine, which the app and
/// this extension both write: a message says it anew while the app is not running. What fails
/// here costs a number that is out of date, so it is told to nobody.
enum SharedWaiting {
    static func read() -> PushWaiting {
        PushWaiting(reading: SharedItem(account: PushWaiting.account)?.read())
    }

    static func write(_ waiting: PushWaiting) {
        if let bytes = waiting.bytes {
            SharedItem(account: PushWaiting.account)?.write(bytes)
        }
    }
}
