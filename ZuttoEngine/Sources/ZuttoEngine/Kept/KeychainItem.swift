//
//  KeychainItem.swift
//  ZuttoEngine
//

/// What the engine keeps in the keychain.
nonisolated enum KeychainItem: String, CaseIterable, Sendable {
    case phoneKey = "phone-key"
    case installation
}
