//
//  PushRecipient.swift
//  Zutto
//

import Foundation

/// A phone as one machine's agent seals messages for it: what the phone handed that
/// machine, and no other. With what is in it nobody opens a message, also none that this
/// machine sealed before: that takes the private key, which stays on the phone (`PushKeys`).
public nonisolated struct PushRecipient: Sendable {
    /// The phone's id for this machine: another one for each machine.
    public let phone: UUID

    /// What the phone and this machine share.
    public let secret: PushSecret

    let publicKey: P384.KeyAgreement.PublicKey

    /// - Parameter publicKey: A point of P-384, uncompressed, 97 bytes.
    /// - Throws: `PushSealError.badKey` when it is none.
    public init(phone: UUID, publicKey: Data, secret: PushSecret) throws(PushSealError) {
        guard publicKey.count == PushSeal.publicKeySize,
              let key = try? P384.KeyAgreement.PublicKey(x963Representation: publicKey)
        else {
            throw .badKey
        }

        self.init(phone: phone, publicKey: key, secret: secret)
    }

    init(phone: UUID, publicKey: P384.KeyAgreement.PublicKey, secret: PushSecret) {
        self.phone = phone
        self.publicKey = publicKey
        self.secret = secret
    }

    /// The public key as the phone handed it over.
    public var publicKeyBytes: Data {
        publicKey.x963Representation
    }

    var pskID: Data {
        PushKeys.pskID(of: phone)
    }
}
