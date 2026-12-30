//
//  SystemKeychain.swift
//  ZuttoEngine
//

internal import Foundation
internal import os
internal import Security
internal import ZuttoPush

/// The system's keychain. An item is a generic password on this device only, so that it is
/// in no backup and moves to no other phone.
///
/// - `phone-key` and `installation` are the app's own, and readable only while the phone is
///   unlocked. **They name no access group**, as the ones an older app wrote do not, and so
///   lie in the app's first: its entitlements have to name the app's own group first, or
///   this phone's key would lie where the extension reads it. `check.sh` holds the order,
///   and the tests in the engine's test app hold where the items are.
/// - `push` lies in the group that app and extension share, and is readable once the phone
///   was unlocked since it started, as messages come to a locked phone.
nonisolated struct SystemKeychain: KeychainKeeping {
    /// What the items are kept under, beside each item's own name. A test has its own.
    var service = PushShared.service

    /// The access group app and extension share, by its full name; `nil` in an app that has
    /// none, whose keychain then neither hands out nor keeps `push`.
    var sharedGroup: String?

    @concurrent
    func read(_ item: KeychainItem) async -> Kept<Data> {
        guard var query = query(for: item) else {
            return .closed
        }

        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)

        switch status {
        case errSecSuccess:
            guard let data = found as? Data else {
                return .closed
            }

            return .found(data)

        case errSecItemNotFound:
            return .missing

        default:
            EngineLog.kept.notice("The keychain did not hand out \(item.rawValue, privacy: .public): \(status, privacy: .public)")

            return .closed
        }
    }

    @concurrent
    func write(_ data: Data, as item: KeychainItem) async -> Bool {
        guard let query = query(for: item) else {
            return false
        }

        let contents: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: item == .push ? kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly : kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]

        var status = SecItemUpdate(query as CFDictionary, contents as CFDictionary)

        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(contents) { _, new in new } as CFDictionary, nil)
        }

        if status != errSecSuccess {
            EngineLog.kept.error("The keychain did not keep \(item.rawValue, privacy: .public): \(status, privacy: .public)")
        }

        return status == errSecSuccess
    }

    /// - Returns: `nil` for the shared item in an app without a shared group.
    private func query(for item: KeychainItem) -> [CFString: Any]? {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: item.rawValue,
            kSecUseDataProtectionKeychain: true,
        ]

        guard item == .push else {
            return query
        }

        guard let sharedGroup else {
            return nil
        }

        query[kSecAttrAccessGroup] = sharedGroup

        return query
    }
}
