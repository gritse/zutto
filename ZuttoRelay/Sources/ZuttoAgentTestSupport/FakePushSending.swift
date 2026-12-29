//
//  FakePushSending.swift
//  ZuttoTests
//

import Synchronization
@testable import ZuttoAgent

/// Hands messages to nobody, and answers each try as the test says.
nonisolated final class FakePushSending: PushSending {
    private struct State {
        var answers: [PushAnswer]
        var sent: [PushMessage] = []
    }

    private let state: Mutex<State>

    /// - Parameter answers: What comes of each try, the last of them of every one after it.
    init(_ answers: PushAnswer...) {
        state = Mutex(State(answers: answers))
    }

    /// Every message it was handed, each as often as it was tried.
    var sent: [PushMessage] {
        state.withLock { $0.sent }
    }

    func send(_ message: PushMessage) async -> PushAnswer {
        state.withLock { state in
            state.sent.append(message)

            return state.answers.count > 1 ? state.answers.removeFirst() : state.answers[0]
        }
    }
}
