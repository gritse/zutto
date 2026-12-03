//
//  WireJSON.swift
//  Hangar
//

import Foundation

/// How the messages of the session protocol are written as JSON and read from it, the
/// same for both directions.
nonisolated enum WireJSON {
    /// A message as the bytes of its JSON. Keys are sorted, so the same message is
    /// always the same bytes, and a slash stays a slash, as in a path.
    ///
    /// Nothing a message holds is beyond JSON: texts, whole numbers and flags. Should
    /// it fail all the same, the bytes are none, which the peer cannot read as a
    /// message, and so ends the connection.
    static func encode(_ message: some Encodable) -> [UInt8] {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        guard let data = try? encoder.encode(message) else {
            return []
        }

        return Array(data)
    }

    /// Reads a message from the bytes of its JSON.
    static func decode<Message: Decodable>(_ type: Message.Type, from payload: [UInt8]) throws(WireError) -> Message {
        do {
            return try JSONDecoder().decode(type, from: Data(payload))
        } catch {
            throw .malformedMessage(String(describing: error))
        }
    }
}
