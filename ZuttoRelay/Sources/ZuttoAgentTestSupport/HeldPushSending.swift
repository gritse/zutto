//
//  HeldPushSending.swift
//  ZuttoTests
//

import Synchronization
@testable import ZuttoAgent

/// Keeps each message on its way until the test says what came of it. One that is withdrawn
/// waits all the same, as an answer can come late.
nonisolated final class HeldPushSending: PushSending {
    private struct State {
        var sent: [PushMessage] = []
        var waiting: [Int: CheckedContinuation<PushAnswer, Never>] = [:]
    }

    private let state = Mutex(State())

    /// Every message it was handed, each as often as it was tried.
    var sent: [PushMessage] {
        state.withLock { $0.sent }
    }

    func send(_ message: PushMessage) async -> PushAnswer {
        await withCheckedContinuation { answered in
            state.withLock { state in
                state.waiting[state.sent.count] = answered
                state.sent.append(message)
            }
        }
    }

    /// Answers the message that was handed over as the so-many-eth, counted from 0.
    func answer(_ index: Int, _ answer: PushAnswer) {
        state.withLock { $0.waiting.removeValue(forKey: index) }?.resume(returning: answer)
    }
}
