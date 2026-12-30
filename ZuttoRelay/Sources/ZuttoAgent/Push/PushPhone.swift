//
//  PushPhone.swift
//  Zutto Agent
//

import Foundation
import ZuttoPush
import ZuttoRelay

/// A phone as this machine reaches it: what it handed over, looked through. What it wants to
/// be told is not in it (`PushWish`). Printed or written to a log, it says nothing of itself,
/// as its address, key and secret are nobody's business.
nonisolated struct PushPhone: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Why what a phone handed over is not taken, in words for the phone's log: which field
    /// is wrong, and never what is in it.
    struct Refusal: Error, Equatable {
        let message: String
    }

    /// The most phones an agent keeps.
    static let most = 16

    /// The most bytes a name and an endpoint have.
    static let nameBytes = 96
    static let endpointBytes = 1_000

    /// The most states a phone can name, and the most bytes each has: a later agent may know
    /// more than this one.
    static let states = 16
    static let stateBytes = 32

    /// The phone's id for this machine, a UUID in the one way it is written, in uppercase.
    let id: String

    let name: String

    let endpoint: URL

    let address: String

    let key: Data
    let secret: PushSecret

    /// Whom a message is sealed for.
    let recipient: PushRecipient

    /// - Throws: Which field is wrong.
    init(_ push: CatalogPush) throws(Refusal) {
        id = try Self.id(in: push)

        // Without control characters, as it ends in the log.
        let name = CatalogLimits.kept(push.name ?? "", bytes: .max)

        guard name.utf8.count <= Self.nameBytes else {
            throw Refusal(message: "a name has at most \(Self.nameBytes) bytes")
        }

        guard push.scheme == CatalogPush.hpkeP384 else {
            throw Refusal(message: "this agent seals with \(CatalogPush.hpkeP384) alone")
        }

        guard let endpoint = push.endpoint.flatMap(Self.endpoint) else {
            throw Refusal(message: "endpoint is no https URL of at most \(Self.endpointBytes) bytes without a user in it")
        }

        guard let address = push.address, Data(base64URL: address)?.count == 32 else {
            throw Refusal(message: "address is not 32 bytes as base64url")
        }

        guard let key = push.key.flatMap(Data.init(base64URL:)) else {
            throw Refusal(message: "key is not base64url")
        }

        guard let secret = push.secret.flatMap(PushSecret.init(text:)) else {
            throw Refusal(message: "secret is not 32 bytes as base64url")
        }

        guard let states = push.states, states.count <= Self.states, states.allSatisfy({ $0.utf8.count <= Self.stateBytes }) else {
            throw Refusal(message: "states is no list of at most \(Self.states) words of at most \(Self.stateBytes) bytes")
        }

        guard let recipient = UUID(uuidString: id).flatMap({ try? PushRecipient(phone: $0, publicKey: key, secret: secret) }) else {
            throw Refusal(message: "key is no point of P-384")
        }

        self.name = name
        self.endpoint = endpoint
        self.address = address
        self.key = key
        self.secret = secret
        self.recipient = recipient
    }

    var description: String {
        "PushPhone"
    }

    var debugDescription: String {
        description
    }

    var customMirror: Mirror {
        Mirror(self, children: [])
    }

    /// The phone a request names.
    static func id(in push: CatalogPush?) throws(Refusal) -> String {
        guard let id = push?.phone.flatMap(UUID.init(uuidString:))?.uuidString else {
            throw Refusal(message: "phone is no UUID")
        }

        return id
    }

    private static func endpoint(_ text: String) -> URL? {
        guard text.utf8.count <= endpointBytes, let parts = URLComponents(string: text), parts.scheme?.lowercased() == "https",
              parts.host?.isEmpty == false, parts.user == nil, parts.password == nil
        else {
            return nil
        }

        return parts.url
    }

    /// What it handed over, for the file, with what it wants.
    func handed(wanting wish: PushWish) -> CatalogPush {
        CatalogPush(
            phone: id,
            name: name,
            endpoint: endpoint.absoluteString,
            address: address,
            scheme: CatalogPush.hpkeP384,
            key: key.base64URL,
            secret: secret.text,
            states: wish.states,
            delay: wish.delay
        )
    }

    /// Whether a message to this one goes another way than to the other, or could be opened
    /// by it no more.
    func isReachedOtherwise(than other: PushPhone) -> Bool {
        endpoint != other.endpoint || address != other.address || key != other.key || secret != other.secret
    }

    static func == (one: PushPhone, other: PushPhone) -> Bool {
        one.id == other.id && one.name == other.name && !one.isReachedOtherwise(than: other)
    }
}
