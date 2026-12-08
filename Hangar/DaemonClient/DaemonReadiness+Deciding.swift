//
//  DaemonReadiness+Deciding.swift
//  Hangar
//

import os
import HangarRelay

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
        var situation = DaemonRoute.Situation(knowsTheAgent: place != nil, hasWaited: hasWaited, isForASession: isForASession)
        var waitsForTheDaemon = false

        while true {
            if let place {
                situation.answer = await answer(waiting: waitsForTheDaemon)
                situation.isLoaded = situation.answer.isTheDaemons ? true : await jobs.isLoaded(place)
                situation.ownOrder = ownOrder
            }

            situation.hasWaited = situation.hasWaited || waitsForTheDaemon
            situation.tried = tried

            let step = DaemonRoute.next(situation)

            switch step {
            case .useDaemon:
                if case .anotherKeeper(let build, let order) = situation.answer {
                    logger.warning("The catalog is kept by another copy of Hangar Agent, \(build, privacy: .public) (\(order?.description ?? "no number", privacy: .public)): this app's agent (\(self.ownOrder?.description ?? "no number", privacy: .public)) leaves it to it")
                }

                say(.daemon)

                return situation.hasWaited

            case .doWithout(let trouble):
                logger.error("The daemon cannot be used, and this Mac's catalog is not reached: \(String(describing: trouble), privacy: .public)")

                say(.unusable(trouble))

                return situation.hasWaited

            case .leaveItForNow:
                say(.unknown)

                return situation.hasWaited

            case .wait:
                break

            case .install, .installAgain, .kickstart:
                await carryOut(step, in: &situation)
            }

            // Whatever was done, the daemon is given its time to answer, unless
            // nothing is there to start it.
            waitsForTheDaemon = situation.installFailure == nil
        }
    }

    /// Installs the agent, installs it again or has its daemon started again.
    private func carryOut(_ step: DaemonRoute.Step, in situation: inout DaemonRoute.Situation) async {
        guard let place else {
            return
        }

        do throws(DaemonJobError) {
            switch step {
            case .install:
                tried.insert(.install)
                situation.hasInstalled = true
                logger.notice("Hangar Agent's launch agent is not loaded, and is installed: \(place.label, privacy: .public)")

                try await jobs.install(place)
                try await stayedLoaded(place)

            case .installAgain:
                tried.insert(.installAgain)
                situation.hasInstalled = true
                logger.notice("The daemon does not answer: its launch agent is booted out and installed anew")

                try? await jobs.bootout(place)
                try await jobs.install(place)
                try await stayedLoaded(place)

            case .kickstart:
                tried.insert(.kickstart)
                logger.notice("The daemon does not answer, and the system is asked to start it again")

                try await jobs.kickstart(place)

            default:
                break
            }
        } catch {
            logger.error("Hangar Agent's launch agent: \(error.message, privacy: .public)")

            if step != .kickstart {
                situation.installFailure = error.message
            }
        }
    }

    /// Fails when the system does not have the launch agent that was just
    /// installed: no daemon is then on its way, and none is waited for.
    private func stayedLoaded(_ place: DaemonPlace) async throws(DaemonJobError) {
        guard await jobs.isLoaded(place) else {
            throw .launchctl(reason: Self.staysUnloaded)
        }
    }
}
