//
//  FakePushServer.swift
//  ZuttoEngine
//

internal import Synchronization
internal import ZuttoPush

/// A server that a test plays: it notes what it is asked, and answers what the test says, or
/// once the test says it. By itself it takes everything.
nonisolated final class FakePushServer: PushServing {
    enum Request: Equatable, Sendable {
        case register(PushRegistration, PushShared.Device)
        case end(PushShared.Device)
    }

    private struct Play {
        var requests: [Request] = []
        var answers: [PushServerAnswer] = []
        var isHeld = false
        var held: [(CheckedContinuation<PushServerAnswer, Never>, PushServerAnswer)] = []
    }

    private let play = Mutex(Play())

    /// What it was asked, in order.
    var requests: [Request] {
        play.withLock { $0.requests }
    }

    /// The next answers, in order. Behind them it takes everything.
    var answers: [PushServerAnswer] {
        get { play.withLock { $0.answers } }
        set { play.withLock { $0.answers = newValue } }
    }

    /// Whether it lets everybody wait. Who waits is answered once it does not.
    var isHeld: Bool {
        get { play.withLock { $0.isHeld } }
        set {
            let answered = play.withLock { play in
                play.isHeld = newValue

                defer {
                    play.held = newValue ? play.held : []
                }

                return newValue ? [] : play.held
            }

            for (waiting, answer) in answered {
                waiting.resume(returning: answer)
            }
        }
    }

    func register(_ registration: PushRegistration, as device: PushShared.Device) async -> PushServerAnswer {
        await answer(.register(registration, device), usually: .stored(refreshAfter: 86_400))
    }

    func end(_ device: PushShared.Device) async -> PushServerAnswer {
        await answer(.end(device), usually: .ended)
    }

    private func answer(_ request: Request, usually: PushServerAnswer) async -> PushServerAnswer {
        await withCheckedContinuation { waiting in
            let answer = play.withLock { play -> PushServerAnswer? in
                play.requests.append(request)

                let answer = play.answers.isEmpty ? usually : play.answers.removeFirst()

                guard !play.isHeld else {
                    play.held.append((waiting, answer))

                    return nil
                }

                return answer
            }

            if let answer {
                waiting.resume(returning: answer)
            }
        }
    }
}
