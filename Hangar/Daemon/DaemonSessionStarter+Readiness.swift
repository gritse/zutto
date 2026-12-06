//
//  DaemonSessionStarter+Readiness.swift
//  Hangar
//

import os
import HangarRelay

// Finding out whether the daemon can be used, and getting it there: the agent is
// registered if it never was, the daemon is asked which build it is, and what
// `DaemonRoute` names next is carried out, until it says to use the daemon or to do
// without it.

extension DaemonSessionStarter {
    /// What a finding out came to.
    nonisolated enum Verdict: Equatable, Sendable {
        /// A daemon of this build answers.
        case daemon

        /// The daemon cannot be used, for this reason: the app starts sessions.
        case ourselves(AgentTrouble)

        /// The agent is not registered, and whoever asked may not register it.
        case notRegistered
    }

    /// Whether the daemon can be used, found out now unless it is known already.
    /// One finding out runs at a time, and whoever asks meanwhile waits for it.
    ///
    /// - Parameter mayRegister: Whether the agent is registered when it is not: at
    ///   a session's start, never at launch.
    func verdict(mayRegister: Bool) async -> Verdict {
        guard !isReady else {
            return .daemon
        }

        if let pass = passUnderWay {
            let verdict = await pass.value

            // A pass that was not allowed to register decides nothing for
            // whoever is.
            guard verdict == .notRegistered, mayRegister else {
                return verdict
            }

            return await self.verdict(mayRegister: mayRegister)
        }

        let pass = Task {
            let verdict = await decide(mayRegister: mayRegister)

            // Before anybody has the verdict: whoever asks from here on starts
            // a pass of their own.
            passUnderWay = nil
            say(Self.standing(for: verdict))

            return verdict
        }

        passUnderWay = pass

        return await pass.value
    }

    private static func standing(for verdict: Verdict) -> AgentStanding {
        switch verdict {
        case .daemon: .daemon
        case .ourselves(let trouble): .app(trouble)
        case .notRegistered: .unknown
        }
    }

    /// Carries out what the route names, one step after the other, until it says
    /// to use the daemon or to do without it.
    private func decide(mayRegister: Bool) async -> Verdict {
        var hasRegistered = false
        var refusal: DaemonRoute.Agent?
        var waitsForTheDaemon = false

        while true {
            let agent = refusal ?? condition()
            let answer = agent == .enabled ? await answer(waiting: waitsForTheDaemon) : .none

            switch DaemonRoute.next(DaemonRoute.Situation(agent: agent, answer: answer, tried: tried)) {
            case .useDaemon:
                isReady = true

                return .daemon

            case .startOurselves(let trouble):
                logger.error("The daemon is not used, and the app starts sessions itself: \(String(describing: trouble), privacy: .public)")

                return .ourselves(trouble)

            case .register:
                guard mayRegister else {
                    return .notRegistered
                }

                // Registered, and the system still does not have it.
                guard !hasRegistered else {
                    return .ourselves(.failed(reason: "the agent stays unregistered"))
                }

                hasRegistered = true
                refusal = register()

            case .askRestart:
                tried.insert(.restart)
                restartAskedAt = .now
                logger.notice("The daemon is another build, and is asked to start again")

                do throws(DaemonAskError) {
                    try await daemon.restart()
                } catch {
                    logger.error("The daemon could not be asked to start again: \(error.message, privacy: .public)")
                }

            case .registerAgain:
                tried.insert(.registerAgain)
                logger.notice("The daemon is another copy of Hangar's, and this copy's agent is registered in its place")

                do throws(SessionAgentError) {
                    try await self.agent.unregister()
                } catch {
                    logger.error("The agent could not be unregistered: \(error.message, privacy: .public)")
                }

                refusal = register()

            case .kickstart:
                // The system is about to start it by itself, and is left to.
                guard !isHeldBackAfterARestart else {
                    logger.notice("The daemon has not come back yet after it was asked to start again: the app starts this session itself")

                    return .ourselves(.noAnswer)
                }

                tried.insert(.kickstart)
                logger.notice("The daemon does not answer, and the system is asked to start it again")

                do throws(SessionAgentError) {
                    try await self.agent.kickstart()
                } catch {
                    logger.error("The daemon could not be started again: \(error.message, privacy: .public)")
                }
            }

            // Whatever was done, the daemon is given a while to answer.
            waitsForTheDaemon = true
        }
    }

    /// Whether the daemon was asked to start again a moment ago, so that the
    /// system may be holding it back: starting it by hand then only delays it.
    private var isHeldBackAfterARestart: Bool {
        guard let restartAskedAt else {
            return false
        }

        return ContinuousClock.now - restartAskedAt < times.restartHold
    }

    /// Where the agent stands with the system, read now.
    private func condition() -> DaemonRoute.Agent {
        switch agent.status {
        case .enabled: return .enabled
        case .requiresApproval: return .needsApproval
        case .notRegistered: return .notRegistered
        }
    }

    /// Registers the agent.
    ///
    /// - Returns: Where the agent stands when the system refused it, or `nil` when
    ///   the system's status now says so.
    private func register() -> DaemonRoute.Agent? {
        do throws(SessionAgentError) {
            try agent.register()

            logger.notice("The agent was registered: the daemon starts the sessions from here on")

            return nil
        } catch .alreadyRegistered {
            return nil
        } catch .deniedByThePerson {
            logger.notice("The agent is registered, and the person has turned Hangar's background activity off")

            return .needsApproval
        } catch {
            logger.error("The agent could not be registered: \(error.message, privacy: .public)")

            return .failed(reason: error.message)
        }
    }

    /// Asks the daemon which build it is.
    ///
    /// - Parameter waiting: Whether a daemon of this build is waited for, for as
    ///   long as one has to answer after it was started: asked again and again
    ///   until one does or the time is up.
    private func answer(waiting: Bool) async -> DaemonRoute.Answer {
        let deadline = ContinuousClock.now + (waiting ? times.settle : .zero)

        while true {
            let answer = await askOnce()

            guard answer != .sameBuild, ContinuousClock.now < deadline else {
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
            return .none
        }

        if let build, hello.build == build.text {
            return .sameBuild
        }

        return .otherBuild(sameProgram: hello.executable != nil && hello.executable == executable)
    }
}
