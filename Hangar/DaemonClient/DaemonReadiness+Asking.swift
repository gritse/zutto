//
//  DaemonReadiness+Asking.swift
//  Hangar
//

import HangarRelay

// Asking the daemon who it is, and reading its answer against the agent in this app.

extension DaemonReadiness {
    /// Asks the daemon which build it is.
    ///
    /// - Parameters:
    ///   - waiting: Whether the daemon is waited for, for as long as one has to
    ///     answer: asked again and again until it does or the time is up.
    ///   - heldBackUntil: Until when the system holds the daemon back, when it was
    ///     found gone: the time it has to answer begins then.
    func answer(waiting: Bool, heldBackUntil: ContinuousClock.Instant? = nil) async -> DaemonRoute.Answer {
        let now = ContinuousClock.now
        let deadline = waiting ? max(now, heldBackUntil ?? now) + times.settle : now

        while true {
            let answer = await askOnce()

            guard answer == .none, ContinuousClock.now < deadline else {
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
            return await keeperOfTheCatalog()
        }

        return hello.build == place?.agent.text ? .thisBuild : .otherBuild
    }

    /// Whether another copy's daemon keeps the catalog, which this agent's daemon
    /// leaves to it: one of a build number as high as this agent's, or higher.
    private func keeperOfTheCatalog() async -> DaemonRoute.Answer {
        guard let hello = try? await daemon.agentHello(), let build = hello.build, ProgramBuild.isBuild(build) else {
            return .none
        }

        guard build != place?.agent.text, (hello.agent ?? 0) >= agentNumber else {
            return .none
        }

        return .anotherAgent(build: build)
    }
}
