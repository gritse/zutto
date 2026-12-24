//
//  SSHSigner.swift
//  Zutto
//

public import CryptoKit
internal import NIOSSH

/// What logs in: a key that signs. Its private half is never read here, so a key that
/// cannot leave the Secure Enclave is one as a key in memory is.
///
/// It is made from a key of CryptoKit's, of the kinds the SSH library signs with.
public struct SSHSigner: Sendable {
    let key: NIOSSHPrivateKey

    /// A P-256 key in memory.
    public init(p256 key: P256.Signing.PrivateKey) {
        self.key = NIOSSHPrivateKey(p256Key: key)
    }

    /// A P-256 key that the Secure Enclave keeps and signs with.
    public init(secureEnclave key: SecureEnclave.P256.Signing.PrivateKey) {
        self.key = NIOSSHPrivateKey(secureEnclaveP256Key: key)
    }

    /// The public half as a line of `authorized_keys` has it, without a comment:
    /// `ecdsa-sha2-nistp256 AAAA…`.
    public var publicKey: String {
        String(openSSHPublicKey: key.publicKey)
    }
}
