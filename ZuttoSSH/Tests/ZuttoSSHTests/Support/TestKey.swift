//
//  TestKey.swift
//  Zutto
//

import CryptoKit
import ZuttoSSH

extension SSHSigner {
    /// A key of the test's own, made anew: a P-256 key in memory, as the Simulator's
    /// is.
    static func fresh() -> SSHSigner {
        SSHSigner(p256: P256.Signing.PrivateKey())
    }
}

extension SSHHostKey {
    /// Some host key no server of a test has.
    static func another() -> SSHHostKey {
        SSHHostKey(line: SSHSigner.fresh().publicKey)!
    }
}

extension SSHLimits {
    /// Limits short enough for a test that waits for one to run out.
    static let short = SSHLimits(connecting: .seconds(3), login: .seconds(2), write: .seconds(1), closing: .seconds(1))
}
