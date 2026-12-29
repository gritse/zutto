//
//  PushKeys.swift
//  Zutto
//

import Foundation

/// What a phone keeps for one machine, to open the messages of that machine's agent: a key
/// pair, a secret and an id, all made on the phone, and others for each machine, so that
/// none can write a message in another's name.
public nonisolated struct PushKeys: Sendable {
    /// The phone's id for the machine.
    public let phone: UUID

    /// What the phone and the machine share.
    public let secret: PushSecret

    let privateKey: P384.KeyAgreement.PrivateKey

    /// New ones, for a machine that has none.
    public init() {
        self.init(phone: UUID(), privateKey: P384.KeyAgreement.PrivateKey(), secret: .random())
    }

    /// The ones that were kept.
    ///
    /// - Parameter privateKey: The key's 48 bytes (`privateKeyBytes`).
    /// - Throws: `PushSealError.badKey` when they are no key.
    public init(phone: UUID, privateKey: Data, secret: PushSecret) throws(PushSealError) {
        guard let key = try? P384.KeyAgreement.PrivateKey(rawRepresentation: privateKey) else {
            throw .badKey
        }

        self.init(phone: phone, privateKey: key, secret: secret)
    }

    private init(phone: UUID, privateKey: P384.KeyAgreement.PrivateKey, secret: PushSecret) {
        self.phone = phone
        self.privateKey = privateKey
        self.secret = secret
    }

    /// The private key, for whoever keeps it on the phone. It never leaves it.
    public var privateKeyBytes: Data {
        privateKey.rawRepresentation
    }

    /// What the machine's agent is handed.
    public var recipient: PushRecipient {
        PushRecipient(phone: phone, publicKey: privateKey.publicKey, secret: secret)
    }

    var pskID: Data {
        Self.pskID(of: phone)
    }

    /// The id as both ends hand it to HPKE: a UUID's text, which is always uppercase.
    static func pskID(of phone: UUID) -> Data {
        Data(phone.uuidString.utf8)
    }
}
