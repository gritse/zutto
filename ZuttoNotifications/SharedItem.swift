//
//  SharedItem.swift
//  ZuttoNotifications
//

import Foundation
import Security
import ZuttoPush

/// An item in the access group that the app shares with this extension: named with each
/// request, so that none is looked for or lands anywhere else.
struct SharedItem {
    private let query: [CFString: Any]

    /// - Returns: `nil` in a build that does not say the group.
    init?(account: String) {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ZuttoPushGroup") as? String else {
            return nil
        }

        query = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: PushShared.service,
            kSecAttrAccount: account,
            kSecAttrAccessGroup: group,
            kSecUseDataProtectionKeychain: true,
        ]
    }

    func read() -> Data? {
        var query = query
        var found: CFTypeRef?

        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess else {
            return nil
        }

        return found as? Data
    }

    /// Keeps it as the app does: on this phone alone, and readable once it was unlocked since
    /// it started.
    func write(_ data: Data) {
        let contents: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]

        if SecItemUpdate(query as CFDictionary, contents as CFDictionary) == errSecItemNotFound {
            SecItemAdd(query.merging(contents) { _, new in new } as CFDictionary, nil)
        }
    }
}
