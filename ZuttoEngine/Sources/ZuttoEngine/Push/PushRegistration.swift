//
//  PushRegistration.swift
//  ZuttoEngine
//

internal import CryptoKit
internal import Foundation
internal import ZuttoPush

/// What the server is told of this phone, whole: it makes what it knows equal to it.
///
/// ```
/// {"app":"com.secfolder.Zutto","environment":"production","service":"apns",
///  "subscriptions":[{"address":"…","id":"5C0D…"}],"target":"<Apple's token>"}
/// ```
nonisolated struct PushRegistration: Encodable, Equatable, Sendable {
    /// One machine that may send this phone messages.
    struct Subscription: Encodable, Equatable, Sendable {
        let id: UUID
        let address: PushSecret
    }

    private let service = "apns"
    let app: String
    let environment: String

    /// Apple's token for this app on this phone, as hex.
    let target: String

    let subscriptions: [Subscription]

    init(app: PushApp, token: String, machines: [PushShared.Machine]) {
        self.app = app.identifier
        environment = app.environment.rawValue
        target = token
        subscriptions = machines.map { Subscription(id: $0.phone, address: $0.address) }
    }

    /// The body of the request.
    var body: Data {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        // Texts alone, which there is always JSON for.
        return (try? encoder.encode(self)) ?? Data()
    }

    /// What tells whether the server was told the same before, without keeping the token.
    var mark: String {
        Data(SHA256.hash(data: body)).base64URL
    }
}
