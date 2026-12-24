//
//  PhoneKeyMaking.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoSSH

/// What makes this phone's key and logs in with it: the phone's chip, or keys in
/// memory for a test. The chip is asked away from the main actor, and whoever asks
/// waits.
nonisolated protocol PhoneKeyMaking: Sendable {
    func make() async -> NewKey

    /// What logs in with a key that was kept; `nil` when this device cannot use it.
    func signer(of kind: KeptKey.Kind, key: Data) async -> SSHSigner?
}
