//
//  PushMessage.swift
//  Zutto Agent
//

import Foundation

/// One sealed message to a phone, as it is handed to the server that passes it on, and, in
/// one line of JSON, to the program that sends it on Linux (`PushProgram`).
///
/// Its address lets whoever has it send the phone something, though nothing that opens, and
/// is the key with which the server finds the phone. So it is a header and never a part of the
/// URL, which logs and the texts of errors show; it is in no log and on no command line; and a
/// message that is printed does not say it.
nonisolated struct PushMessage: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// How long the server keeps a message for a phone that is not reached: 4 hours.
    static let usualLifetime = 14_400

    /// Where the server takes messages: the same for every phone it knows.
    let endpoint: URL

    /// The phone's address for this machine: 43 characters, 32 bytes as base64url.
    let address: String

    /// What a later message has to name to take the place of this one (`Topic`).
    let topic: String

    /// How long it is worth delivering, in seconds (`TTL`).
    let lifetime: Int

    /// The sealed message.
    let body: Data

    init(endpoint: URL, address: String, topic: String, lifetime: Int = usualLifetime, body: Data) {
        self.endpoint = endpoint
        self.address = address
        self.topic = topic
        self.lifetime = lifetime
        self.body = body
    }

    /// The request that hands it to the server.
    ///
    /// Apple counts `Authorization` among the headers the system may one day set itself. It
    /// sends the one it is handed as long as no server asks for a login, and `PushSenderTests`
    /// holds that it does.
    var request: URLRequest {
        var request = URLRequest(url: endpoint)

        request.httpMethod = "POST"
        request.setValue("Bearer \(address)", forHTTPHeaderField: "Authorization")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue(String(lifetime), forHTTPHeaderField: "TTL")
        request.setValue(topic, forHTTPHeaderField: "Topic")
        request.httpBody = body

        return request
    }

    var description: String {
        "a message of \(body.count) bytes"
    }

    var debugDescription: String {
        description
    }

    var customMirror: Mirror {
        Mirror(self, children: [])
    }
}
