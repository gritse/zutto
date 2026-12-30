//
//  PushTest.swift
//  ZuttoEngine
//

/// A message the person asked a machine for, to see that one arrives.
nonisolated struct PushTest: Equatable, Sendable {
    enum Stage: Equatable, Sendable {
        /// The agent was asked, and tries.
        case asked

        /// The server took it, and it is on its way.
        case sent

        /// The app saw it come.
        case arrived

        /// It was sent and did not come in its time.
        case isLate

        /// The agent did not get rid of it: how it went, in its own word, or its words.
        case failed(result: String?, said: String?)
    }

    /// Which one it is, so that the time of an earlier one says nothing of it.
    let number: Int

    var stage = Stage.asked

    /// Whether the agent was sent the request.
    var isSent = false

    /// Whether another one has to wait.
    var isRunning: Bool {
        stage == .asked || stage == .sent
    }
}
