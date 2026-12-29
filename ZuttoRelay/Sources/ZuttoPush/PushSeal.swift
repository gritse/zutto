//
//  PushSeal.swift
//  Zutto
//

import Foundation

/// How a message to a phone is sealed by the agent of a machine, and opened by the phone:
/// whoever passes it on, a server of Zutto's, Apple or Google, can neither read it nor
/// write one.
///
/// It is HPKE (RFC 9180) in its mode with a pre-shared key, one context for each message
/// and one message in it:
///
/// | Part | Value |
/// |---|---|
/// | Suite | DHKEM(P-384, HKDF-SHA384), HKDF-SHA384, AES-256-GCM |
/// | `psk` | The machine's secret, 32 random bytes (`PushSecret`) |
/// | `psk_id` | The phone's id for the machine, a UUID as uppercase text |
/// | `info` | `zutto-push/1`, where 1 is the format |
/// | Associated data | None |
/// | Plaintext | The content, filled with spaces up to 2,048 bytes |
/// | Body | `0x01`, the temporary public key (97 bytes), the ciphertext with its tag |
///
/// So every body has 2,162 bytes, and its size says nothing. Spaces behind a JSON object
/// are skipped by whoever reads it.
///
/// The format keeps its meaning for good, as an agent is updated late: another way to seal
/// is another number in front, with an `info` of its own. The tag does not cover the
/// first byte, which is compared here, and the `info` binds the rest to it.
///
/// The libraries take a secret of any length, none at all too: what holds it to its 32
/// bytes is `PushSecret`, which there is no other way to hand one in than.
public nonisolated enum PushSeal {
    /// The number in front of a body.
    static let format: UInt8 = 1

    /// What both ends bind the keys of a message to.
    static let info = Data("zutto-push/1".utf8)

    /// How many bytes a content has once it is filled up.
    public static let contentSize = 2_048

    /// How many bytes a body has.
    public static let bodySize = 1 + publicKeySize + contentSize + tagSize

    /// How many bytes a public key of the curve has, uncompressed.
    static let publicKeySize = 97

    /// How many bytes the tag behind the ciphertext has.
    static let tagSize = 16

    static let suite = HPKE.Ciphersuite.P384_SHA384_AES_GCM_256

    /// What a phone gets: a content, sealed for it alone.
    ///
    /// - Throws: `PushSealError.contentTooLong` for more than `contentSize` bytes.
    public static func seal(_ content: Data, for recipient: PushRecipient) throws -> Data {
        guard content.count <= contentSize else {
            throw PushSealError.contentTooLong
        }

        var sender = try HPKE.Sender(
            recipientKey: recipient.publicKey,
            ciphersuite: suite,
            info: info,
            presharedKey: recipient.secret.key,
            presharedKeyIdentifier: recipient.pskID
        )
        let filled = content + Data(repeating: UInt8(ascii: " "), count: contentSize - content.count)
        let ciphertext = try sender.seal(filled)

        return Data([format]) + sender.encapsulatedKey + ciphertext
    }

    /// The content of a body, with the spaces it was filled up with.
    ///
    /// - Throws: `PushSealError.unknownFormat` for a body of another format, which a newer
    ///   agent may write, and `.notForThisPhone` for one that does not open, whatever the
    ///   reason: another key, secret or id, or a byte that is not as it was sealed.
    public static func open(_ body: Data, with keys: PushKeys) throws -> Data {
        guard let first = body.first else {
            throw PushSealError.notForThisPhone
        }

        guard first == format else {
            throw PushSealError.unknownFormat(first)
        }

        let sealed = body.dropFirst()

        guard sealed.count > publicKeySize + tagSize else {
            throw PushSealError.notForThisPhone
        }

        do {
            var recipient = try HPKE.Recipient(
                privateKey: keys.privateKey,
                ciphersuite: suite,
                info: info,
                encapsulatedKey: Data(sealed.prefix(publicKeySize)),
                presharedKey: keys.secret.key,
                presharedKeyIdentifier: keys.pskID
            )

            return try recipient.open(Data(sealed.dropFirst(publicKeySize)))
        } catch {
            throw PushSealError.notForThisPhone
        }
    }
}
