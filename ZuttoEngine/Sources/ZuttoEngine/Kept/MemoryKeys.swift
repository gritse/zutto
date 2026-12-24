//
//  MemoryKeys.swift
//  ZuttoEngine
//

internal import CryptoKit
internal import Foundation
internal import Synchronization
internal import ZuttoSSH

/// Keys in memory, for tests, which run on a Mac: software keys, made and used
/// without a chip.
nonisolated final class MemoryKeys: PhoneKeyMaking {
    private struct Play {
        var makes = NewKey.made(kind: .software, key: Data())
        var usesNone = false
        var made = 0
    }

    private let play = Mutex(Play())

    /// What making a key comes to, when not a key: `notNow`, as on a phone that is
    /// locked, or `never`, as on one without a chip.
    var makes: NewKey {
        get { play.withLock { $0.makes } }
        set { play.withLock { $0.makes = newValue } }
    }

    /// Whether no kept key can be used, as one that another phone's chip made.
    var usesNone: Bool {
        get { play.withLock { $0.usesNone } }
        set { play.withLock { $0.usesNone = newValue } }
    }

    /// How many keys were made.
    var made: Int {
        play.withLock { $0.made }
    }

    func make() async -> NewKey {
        play.withLock { play in
            guard case .made = play.makes else {
                return play.makes
            }

            play.made += 1

            return .made(kind: .software, key: P256.Signing.PrivateKey().rawRepresentation)
        }
    }

    func signer(of kind: KeptKey.Kind, key: Data) async -> SSHSigner? {
        guard !usesNone, kind == .software else {
            return nil
        }

        return (try? P256.Signing.PrivateKey(rawRepresentation: key)).map(SSHSigner.init(p256:))
    }
}
