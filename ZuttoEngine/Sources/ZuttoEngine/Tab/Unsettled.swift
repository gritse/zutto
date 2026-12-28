//
//  Unsettled.swift
//  ZuttoEngine
//

/// What was typed into an attach and may not have arrived.
nonisolated enum Unsettled: Equatable, Sendable {
    /// Messages, in the order they were sent. Keys that were typed beside them are not
    /// told: a message is what the person can do something about.
    case messages([Message.ID])

    case keys

    var messages: [Message.ID] {
        switch self {
        case .messages(let ids): ids
        case .keys: []
        }
    }
}
