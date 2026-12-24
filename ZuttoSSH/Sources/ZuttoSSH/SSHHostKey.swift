//
//  SSHHostKey.swift
//  Zutto
//

internal import CryptoKit
internal import Foundation
internal import NIOSSH

/// A machine's host key: what it proves its identity with, and what is kept to know
/// it again.
public struct SSHHostKey: Hashable, Sendable {
    /// The key as a line of `known_hosts` has it after the name, and as it is kept:
    /// `ssh-ed25519 AAAA…`, without a comment.
    public let line: String

    /// A kept key. `nil` for a line that is no host key this package can check: one of
    /// another kind than Ed25519 and ECDSA, or one that cannot be read.
    public init?(line: String) {
        guard let key = try? NIOSSHPublicKey(openSSHPublicKey: line) else {
            return nil
        }

        self.init(key)
    }

    init(_ key: NIOSSHPublicKey) {
        line = String(openSSHPublicKey: key)
    }

    /// The key's kind, as SSH names it: `ssh-ed25519`, `ecdsa-sha2-nistp256`.
    public var kind: String {
        String(line.prefix { $0 != " " })
    }

    /// The key's fingerprint as `ssh-keygen -l` prints it: `SHA256:` and the hash in
    /// base64 without padding.
    public var fingerprint: String {
        let words = line.split(separator: " ")

        guard words.count >= 2, let bytes = Data(base64Encoded: String(words[1])) else {
            return ""
        }

        let digest = Data(SHA256.hash(data: bytes)).base64EncodedString()

        return "SHA256:" + digest.trimmingCharacters(in: ["="])
    }
}
