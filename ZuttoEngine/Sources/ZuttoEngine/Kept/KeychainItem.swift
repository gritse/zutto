//
//  KeychainItem.swift
//  ZuttoEngine
//

/// What the engine keeps in the keychain.
nonisolated enum KeychainItem: String, CaseIterable, Sendable {
    case phoneKey = "phone-key"
    case installation

    /// What app and extension share, to tell this phone of its machines (`PushShared`).
    case push

    /// How many tabs need the person on each machine, which both write (`PushWaiting`).
    case waiting

    /// Whether the extension is to reach it, too, also while the phone is locked.
    var isShared: Bool {
        switch self {
        case .phoneKey, .installation: false
        case .push, .waiting: true
        }
    }
}
