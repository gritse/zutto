//
//  PushSecret+Names.swift
//  Zutto
//

import Foundation

// The names in and beside a message, made from the machine's secret so that they are the
// same at each try and after a restart of the agent, need no storage, and tell nobody who
// passes a message on what it is about.
//
// They are made with a key of their own, so that the secret itself is used by HPKE alone:
//
//     names = HKDF-SHA256(secret, no salt, info "zutto-push/1 names", 32 bytes)
//
// How they are made keeps its meaning for good: a phone compares the names of an older
// agent's messages with those of a newer one's.

public nonisolated extension PushSecret {
    /// The name of a message (`PushContent.id`), by which a phone tells one it had
    /// already: the first 16 bytes of
    ///
    ///     HMAC-SHA256(names, session ‖ record ‖ state ‖ began)
    ///
    /// Each part is its text as UTF-8, `began` in decimal digits, with its length in
    /// bytes in front, four bytes, the highest first, so that no two different messages
    /// have the same parts in a row.
    ///
    /// - Parameters:
    ///   - session: The session the message is about, as the catalog has its id.
    ///   - record: Which of the program's records it is; empty for its only one.
    ///   - state: The state it tells.
    ///   - began: When the state began, in milliseconds since 1970.
    /// - Returns: 22 characters, base64url without padding.
    func messageID(session: String, record: String, state: String, began: Int) -> String {
        var parts = Data()

        for part in [session, record, state, String(began)] {
            let bytes = Data(part.utf8)

            withUnsafeBytes(of: UInt32(bytes.count).bigEndian) { parts.append(contentsOf: $0) }
            parts.append(bytes)
        }

        return Data(HMAC<SHA256>.authenticationCode(for: parts, using: names).prefix(16)).base64URL
    }

    /// What a message about a session is sent under (the header `Topic`), so that a later
    /// one takes the place of one that was not delivered yet: the first 24 bytes of
    ///
    ///     HMAC-SHA256(names, "topic" ‖ session)
    ///
    /// - Returns: 32 characters, base64url without padding, the most the header has.
    func topic(session: String) -> String {
        Data(HMAC<SHA256>.authenticationCode(for: Data(("topic" + session).utf8), using: names).prefix(24)).base64URL
    }

    internal var names: SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: key, info: Data("zutto-push/1 names".utf8), outputByteCount: 32)
    }
}
