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
///   unlocked. **They lie in the app's own access group, by its name**, and are looked for
///   there first: in the other this phone's key would lie where the extension reads. An older
///   app named none, and its items lie in the same group, as its only one. **One that is not
///   there is looked for once more wherever the app reaches**, before anybody makes another: if
///   the name the app says were not the group it is signed for, every machine would refuse a
///   new key.
/// - `push` and `waiting` lie in the group that app and extension share, and are readable once
///   the phone was unlocked since it started, as messages come to a locked phone.
nonisolated struct SystemKeychain: KeychainKeeping {
    /// What the items are kept under, beside each item's own name. A test has its own.
    var service = PushShared.service

    /// The access group app and extension share, by its full name; `nil` in an app that has
    /// none, whose keychain then neither hands out nor keeps what is shared.
    var sharedGroup: String?

    /// The app's own access group, by its full name.
    var ownGroup: String?

    /// The keychain of the app that runs, which says both groups in its Info.plist.
    static var ofThisApp: SystemKeychain {
        SystemKeychain(
            sharedGroup: Bundle.main.object(forInfoDictionaryKey: "ZuttoPushGroup") as? String,
            ownGroup: Bundle.main.object(forInfoDictionaryKey: "ZuttoOwnGroup") as? String
        )
    }

    @concurrent
    func read(_ item: KeychainItem) async -> Kept<Data> {
        let named = query(for: item).map { look(for: item, $0) } ?? .closed

        guard named.found == nil, !item.isShared else {
            return named
        }

        // In any group the app is in.
        let anywhere = look(for: item, query(named: item))

        if anywhere.found != nil {
            EngineLog.kept.fault("The keychain has \(item.rawValue, privacy: .public) in another group than the app says is its own (ZuttoOwnGroup)")
        }

        // Only a group that is the app's can be said to have none: whoever hears that makes one.
        return named == .missing || anywhere.found != nil ? anywhere : .closed
    }

    private func look(for item: KeychainItem, _ query: [CFString: Any]) -> Kept<Data> {
        var query = query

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
            kSecAttrAccessible: item.isShared ? kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly : kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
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

    /// - Returns: `nil` in an app that does not say the group the item belongs into: nothing is
    ///   kept anywhere else instead.
    private func query(for item: KeychainItem) -> [CFString: Any]? {
        guard let group = item.isShared ? sharedGroup : ownGroup else {
            return nil
        }

        return query(named: item).merging([kSecAttrAccessGroup: group]) { _, new in new }
    }

    private func query(named item: KeychainItem) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: item.rawValue,
            kSecUseDataProtectionKeychain: true,
        ]
    }
}
