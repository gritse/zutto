//
//  PushPhoneBench.swift
//  ZuttoAgentTests
//

import Foundation
@testable import ZuttoAgent
@testable import ZuttoPush
@testable import ZuttoRelay

/// A phone as a test plays it: its keys, with which it opens what it is sent, and what it
/// hands the agent.
nonisolated struct PushPhoneBench {
    let keys = PushKeys()
    var address = PushMessage.sampleAddress

    var id: String {
        keys.phone.uuidString
    }

    func push(states: [String] = ["blocked"], delay: Int? = 0) -> CatalogPush {
        CatalogPush(
            phone: id,
            name: "Test iPhone",
            endpoint: "https://push.example/v1/push",
            address: address,
            scheme: CatalogPush.hpkeP384,
            key: keys.recipient.publicKeyBytes.base64URL,
            secret: keys.secret.text,
            states: states,
            rules: .waiting(delay, settle: 0)
        )
    }

    func opened(_ message: PushMessage) throws -> PushContent {
        try PushContent(opening: message.body, with: keys)
    }
}
