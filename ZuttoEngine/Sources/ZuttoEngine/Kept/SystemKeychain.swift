//
//  SystemKeychain.swift
//  ZuttoEngine
//

internal import Foundation
internal import os
internal import Security

/// The system's keychain. An item is a generic password of the app's own, readable
/// only while the phone is unlocked and on this device only, so that it is in no
/// backup and moves to no other phone.
nonisolated struct SystemKeychain: KeychainKeeping {
    /// What the items are kept under, beside each item's own name. A test has its own.
    var service = "Zutto"

    @concurrent
    func read(_ item: KeychainItem) async -> Kept<Data> {
        var query = query(for: item)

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
        let query = query(for: item)
        let contents: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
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

    private func query(for item: KeychainItem) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: item.rawValue,
            kSecUseDataProtectionKeychain: true,
        ]
    }
}
