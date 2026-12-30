//
//  SharedKeys.swift
//  ZuttoNotifications
//

import Foundation
import Security
import ZuttoPush

/// The one keychain item that the app shares with this extension. The access group it lies in
/// is the only one of the app's that this extension is in: this phone's key for logging in to
/// the machines is out of its reach.
enum SharedKeys {
    /// What the item says, or `nil` when it is not handed out, as before the phone was
    /// unlocked for the first time since it started.
    static func read() -> PushShared? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ZuttoPushGroup") as? String else {
            return nil
        }

        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: PushShared.service,
            kSecAttrAccount: PushShared.account,
            kSecAttrAccessGroup: group,
            kSecUseDataProtectionKeychain: true,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var found: CFTypeRef?

        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let item = found as? Data else {
            return nil
        }

        return PushShared(reading: item)
    }
}
