//
//  DaemonReadiness+Deciding.swift
//  Hangar
//

import os

// Getting the daemon ready: the situation is read, `DaemonRoute` names the next step,
// the step is carried out, and the situation is read again, until the route says to
// use the daemon or to do without it. Nothing is decided here.

extension DaemonReadiness {
    /// Carries out what the route names, one step after the other.
    ///
    /// - Parameter hasWaited: Whether the daemon was given its time to answer a
    ///   moment ago, by a look this followed at once.
    /// - Returns: Whether the daemon was given its time to answer.
    func decide(isForASession: Bool, hasWaited: Bool) async -> Bool {
        if isForASession, isRefusalStale {
            refusal = nil
            isRefusalStale = false
        }

        var situation = DaemonRoute.Situation(registration: .notRegistered, hasWaited: hasWaited, isForASession: isForASession)
        var waitsForTheDaemon = false

        // Looked into once, here: the daemon is waited for once. One that was found
        // gone so long ago that its time to answer is over, and nobody looked into it
        // then, is not on its way back any more: it is not waited for again.
        var heldBackUntil = self.heldBackUntil

        self.heldBackUntil = nil

        if let until = heldBackUntil, until + times.settle < .now {
            heldBackUntil = nil
        }

        situation.wasFoundGone = heldBackUntil != nil

        while true {
            let status = agent.status

            // A refusal is about an agent the system does not have: once it has one,
            // the refusal is over, also when the agent is unregistered later.
            if status != .notRegistered {
                refusal = nil
                isRefusalStale = false
            }

            // A look tells nothing of a refusal the person may have mended since:
            // the next session asks the system again.
            let kept = isForASession || !isRefusalStale ? refusal : nil

            situation.registration = DaemonRoute.Registration(status: status, refusal: kept)
            situation.answer = situation.registration == .enabled
                ? await answer(waiting: waitsForTheDaemon, heldBackUntil: heldBackUntil)
                : .none
            situation.hasWaited = situation.hasWaited || waitsForTheDaemon
            situation.tried = tried
            situation.wasRestartedLately = wasRestartedLately

            switch DaemonRoute.next(situation) {
            case .useDaemon:
                say(.daemon)

                return situation.hasWaited

            case .startOurselves(let trouble):
                logger.error("The daemon is not used, and the app starts sessions itself: \(String(describing: trouble), privacy: .public)")

                say(.app(trouble))

                return situation.hasWaited

            case .leaveItForNow:
                say(.unknown)

                return situation.hasWaited

            case .wait:
                if situation.wasFoundGone {
                    logger.notice("The daemon was found gone, and is waited for: the system starts it again no sooner than ten seconds after it last started it")
                }

            case .register:
                situation.hasRegistered = true
                refusal = register()

            case .askRestart:
                tried.insert(.restart)
                restartAskedAt = .now
                logger.notice("The daemon is another build, or runs a program at another path, and is asked to start again")

                do throws(DaemonAskError) {
                    try await daemon.restart()
                } catch {
                    logger.error("The daemon could not be asked to start again: \(error.message, privacy: .public)")
                }

            case .registerAgain:
                tried.insert(.registerAgain)
                situation.hasRegistered = true
                logger.notice("The daemon is not this copy's, or is not started by the system: this copy's agent is registered anew")

                do throws(LaunchAgentError) {
                    try await agent.unregister()
                } catch {
                    logger.error("The agent could not be unregistered: \(error.message, privacy: .public)")
                }

                refusal = register()

            case .kickstart:
                tried.insert(.kickstart)
                logger.notice("The daemon does not answer, and the system is asked to start it again")

                do throws(LaunchAgentError) {
                    try await agent.kickstart()
                } catch {
                    logger.error("The daemon could not be started again: \(error.message, privacy: .public)")
                }
            }

            // Whatever was done, the daemon is given its time to answer.
            waitsForTheDaemon = true
        }
    }

    /// Whether the daemon was asked to start again a moment ago, so that the
    /// system may be holding it back.
    private var wasRestartedLately: Bool {
        guard let restartAskedAt else {
            return false
        }

        return ContinuousClock.now - restartAskedAt < times.restartHold
    }

    /// Registers the agent.
    ///
    /// - Returns: Where the agent stands when the system refused it, or `nil` when
    ///   the system's status now says so.
    private func register() -> DaemonRoute.Registration? {
        do throws(LaunchAgentError) {
            try agent.register()

            logger.notice("The agent was registered: the daemon starts the sessions from here on")

            return nil
        } catch .alreadyRegistered {
            return nil
        } catch .deniedByThePerson(let reason) {
            logger.notice("The agent is registered, and the person has turned Hangar's background activity off: \(reason, privacy: .public)")

            return .needsApproval
        } catch .notPermitted(let reason) {
            logger.notice("The agent could not be registered: the system did not permit it, as it does not while the person has Hangar's background activity turned off: \(reason, privacy: .public)")

            return .needsApproval
        } catch {
            logger.error("The agent could not be registered: \(error.message, privacy: .public)")

            return .failed(reason: error.message)
        }
    }
}
