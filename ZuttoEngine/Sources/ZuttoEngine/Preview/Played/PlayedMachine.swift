//
//  PlayedMachine.swift
//  ZuttoEngine
//

#if DEBUG

internal import CryptoKit
internal import Foundation
internal import ZuttoSSH

/// One machine of a made-up store: where it is reached, what it does when it is
/// asked, and its Zutto.
final class PlayedMachine {
    let id: Machine.ID
    let host: String
    let system: MachineSystem

    /// What it does now, which the engine comes to stand by.
    var cause: PlayedCause

    let agent: PlayedZutto

    /// Whether its list was known before whatever is wrong now.
    let hadAList: Bool

    /// Whether its host key counts as trusted before, so that it is trusted as soon
    /// as it is asked about.
    var trustsItself = false

    init(id: Machine.ID, host: String, system: MachineSystem, cause: PlayedCause, agent: PlayedZutto, hadAList: Bool) {
        self.id = id
        self.host = host
        self.system = system
        self.cause = cause
        self.agent = agent
        self.hadAList = hadAList
    }

    /// The host key the machine shows.
    nonisolated static func hostKey(of host: String, changed: Bool = false) -> SSHHostKey {
        key(madeFrom: host + (changed ? " anew" : ""))
    }

    /// An Ed25519 host key that is the same in every run for the same word, so that
    /// a fingerprint in a picture stays what it was.
    private nonisolated static func key(madeFrom word: String) -> SSHHostKey {
        let seed = Data(SHA256.hash(data: Data(word.utf8)))
        let key = (try? Curve25519.Signing.PrivateKey(rawRepresentation: seed)) ?? Curve25519.Signing.PrivateKey()
        let kind = "ssh-ed25519"

        var bytes = Data()

        for part in [Data(kind.utf8), key.publicKey.rawRepresentation] {
            withUnsafeBytes(of: UInt32(part.count).bigEndian) { bytes.append(contentsOf: $0) }
            bytes.append(part)
        }

        // A key of this kind always reads.
        return SSHHostKey(line: kind + " " + bytes.base64EncodedString())!
    }
}

#endif
