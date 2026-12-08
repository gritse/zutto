//
//  DaemonReadiness+Asking.swift
//  Hangar
//

import HangarRelay

// Asking the daemon who it is, and reading its answer against the agent in this app.

extension DaemonReadiness {
    /// Asks the daemon which build it is.
    ///
    /// - Parameter waiting: Whether the daemon is waited for, for as long as one has
    ///   to answer: asked again and again until it does or the time is up.
    func answer(waiting: Bool) async -> DaemonRoute.Answer {
        let deadline = waiting ? ContinuousClock.now + times.settle : .now

        while true {
            let answer = await askOnce()

            guard !isSettled(answer), ContinuousClock.now < deadline else {
                return answer
            }

            try? await Task.sleep(for: times.pause)
        }
    }

    private func askOnce() async -> DaemonRoute.Answer {
        let hello: DaemonHello

        do throws(DaemonAskError) {
            hello = try await daemon.hello()
        } catch {
            return await keeper()
        }

        return hello.build == place?.agent.text ? .thisBuild : .otherBuild
    }

    /// Whether an answer is one to stop waiting at: this agent's daemon's, or a
    /// keeper of the catalog that this agent's daemon leaves it to.
    private func isSettled(_ answer: DaemonRoute.Answer) -> Bool {
        switch answer {
        case .thisBuild, .otherBuild:
            true

        case .anotherKeeper(_, let order):
            DaemonRoute.keeperComesFirst(order, before: ownOrder)

        case .none:
            false
        }
    }
}
