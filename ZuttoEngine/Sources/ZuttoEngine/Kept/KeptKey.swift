//
//  KeptKey.swift
//  ZuttoEngine
//

internal import Foundation

/// This phone's key as the keychain keeps it.
///
///     {"format":1,"key":"<the key's data, base64>","kind":"secure-enclave","public":"ecdsa-sha2-nistp256 AAAA… Zutto on iPhone, 2026-12-24"}
nonisolated struct KeptKey: Codable, Equatable, Sendable {
    var format = KeptFormat.current
    var kind: Kind

    /// For a key of the Secure Enclave a block only this phone's chip can use; for a
    /// software key the key itself.
    var key: Data

    /// The whole line for `authorized_keys`, which ends with a comment that names the
    /// key, so that it can be found on a machine and removed.
    var `public`: String

    enum Kind: String, Codable, Sendable {
        case secureEnclave = "secure-enclave"

        /// A key in memory, which only the Simulator and tests make and use.
        case software
    }
}
