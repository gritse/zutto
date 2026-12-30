//
//  KeychainKeeping.swift
//  ZuttoEngine
//

internal import Foundation

/// The phone's keychain, or one a test plays. What is kept there can be read only
/// while the phone is unlocked, but for what the extension needs for a message that comes while
/// it is locked (`KeychainItem.isShared`), and never leaves the phone, in a backup or otherwise.
///
/// The system's keychain blocks whoever asks it, so it is asked away from the main
/// actor, and whoever asks waits.
nonisolated protocol KeychainKeeping: Sendable {
    /// What is kept as an item. `closed` for every answer but the item or "there is
    /// none": the keychain is closed while the phone is locked.
    func read(_ item: KeychainItem) async -> Kept<Data>

    /// Keeps an item, in place of the one there.
    ///
    /// - Returns: Whether it is kept.
    func write(_ data: Data, as item: KeychainItem) async -> Bool
}
