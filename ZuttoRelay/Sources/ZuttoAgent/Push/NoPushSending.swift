//
//  NoPushSending.swift
//  Zutto Agent
//

/// Hands messages to nobody: what a desk has until it is told what sends them, as in a test
/// that is about something else.
nonisolated struct NoPushSending: PushSending {
    func send(_ message: PushMessage) async -> PushAnswer {
        .later(after: nil, why: "nothing sends messages here")
    }
}
