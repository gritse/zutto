//
//  PushSending.swift
//  Zutto Agent
//

/// Hands a message to the server, once. On a Mac the agent does it itself (`PushSender`); on
/// Linux a program of its own does (`PushHelper`). Tests play it (`FakePushSending`).
///
/// It throws nothing: whatever happens is an answer. A task that is cancelled has the try
/// broken off, whose answer says nothing then.
nonisolated protocol PushSending: Sendable {
    func send(_ message: PushMessage) async -> PushAnswer
}
