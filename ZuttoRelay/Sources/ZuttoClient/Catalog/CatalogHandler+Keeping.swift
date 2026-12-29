//
//  CatalogHandler+Keeping.swift
//  Zutto
//

import os
import ZuttoProtocol

// How the handler keeps a connection: connects, follows it to its end, and connects
// again as its machine's `Times` say.

extension CatalogHandler {
    /// Connects, follows the connection to its end, and connects again, until no
    /// agent is reached for `times.tries` tries in a row, the connection ended and is
    /// not made again by the handler itself (`Reconnecting.never`), the way to the
    /// machine says that it waits for the person, or the handler is stopped. Then it
    /// says why the agent is not reached any more, once.
    func keepConnected() async {
        var failed = 0
        var trouble = CatalogTrouble.connectionEnded

        while failed < times.tries {
            if failed > 0 {
                try? await timing.sleep(for: times.pause)
            }

            guard !Task.isCancelled else {
                return
            }

            tryingSince = timing.now

            do throws(CatalogTrouble) {
                let connection = try await agent.connect(onReached: machineIsReached)

                hasTried()

                // Stopped while it was being made: what was made goes, unsaid.
                guard !Task.isCancelled else {
                    agent.disconnect()

                    return
                }

                sentAt = [:]
                logger.notice("The agent on \(self.machine.remoteName ?? "this Mac", privacy: .public) is \(Self.version(of: connection.greeting), privacy: .public)")
                onAction(.connected(machine, seed: seed, build: build, greeting: connection.greeting))

                let followed = await follow(connection.lines)

                failed = followed.delivered ? 1 : failed + 1
                trouble = Self.trouble(endingWith: followed)

                guard times.reconnects == .always else {
                    break
                }
            } catch {
                hasTried()

                failed += 1
                trouble = error
            }

            // A way that waits for the person is asked no more, however many tries
            // the handler has left: only the person's own try asks it again.
            if case .needsThePerson = trouble {
                break
            }
        }

        guard !Task.isCancelled else {
            return
        }

        onAction(.unreachable(machine, trouble))
    }

    /// The try is over. One that was stopped leaves alone what a later one has.
    private func hasTried() {
        guard !Task.isCancelled else {
            return
        }

        tryingSince = nil
        awaitingAgent?.cancel()
    }

    /// The way to the machine is there, and its agent has yet to answer over it. Over the
    /// connection from before, its tabs go on at once. Over a new one they attach once
    /// the agent told its catalog, which may have changed meanwhile, and without it
    /// only when it does not answer in its time.
    private func machineIsReached(isSameConnection: Bool) {
        guard let limits = times.wakeCheck, !Task.isCancelled else {
            return
        }

        isInDoubt = false

        guard !isSameConnection else {
            sayItIsReached(isSameConnection: true)

            return
        }

        awaitingAgent = Task {
            guard (try? await timing.sleep(for: limits.agentAnswer)) != nil, !Task.isCancelled else {
                return
            }

            sayItIsReached(isSameConnection: false)
        }
    }

    /// Which agent it is, for the log: the release with the build number, or the one
    /// of them it says. What the person reads of it is each app's to word
    /// (`AgentGreeting.versionText` on the Mac), and says the same.
    static func version(of greeting: AgentGreeting) -> String {
        switch (greeting.version, greeting.agent) {
        case (let version?, let agent?): "\(version) (\(agent))"
        case (let version?, nil): version
        case (nil, let agent?): "build \(agent)"
        case (nil, nil): "of no version it says"
        }
    }

    /// Why a connection that was made ended: given up for a request or a `ping` left
    /// unanswered, whatever `ssh` said after it; handed over, when the agent said it
    /// retires; or as its channel said it.
    static func trouble(endingWith followed: FollowedConnection) -> CatalogTrouble {
        if followed.gaveUp {
            return .noReply
        }

        if followed.isHandOver {
            return .handingOver
        }

        return followed.ending ?? .connectionEnded
    }
}
