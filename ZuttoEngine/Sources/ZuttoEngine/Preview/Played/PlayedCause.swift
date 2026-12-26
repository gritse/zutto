//
//  PlayedCause.swift
//  ZuttoEngine
//

#if DEBUG

internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoSSH

/// What a played machine does so that the engine comes to stand with it as a screen
/// is to be shown: the cause of a standing. Each kind of trouble has one, the
/// plainest that brings it about for real.
nonisolated struct PlayedCause {
    /// Which host key the phone keeps for the machine's place.
    enum KeptKey {
        /// The one the machine shows.
        case same

        /// None: the machine's key is asked about.
        case none

        /// Another one: the machine's key reads as changed.
        case other
    }

    var keptKey = KeptKey.same
    var login = PlayedSSH.Login.takes

    /// Whether the machine takes no more programs on a link that works.
    var refusesToRun = false

    var agent = PlayedZutto.Answer.answers

    /// What whoever follows the machine's agent says of its first answer, when that
    /// is no connection: what the engine's own way from the cause comes to, which a
    /// test holds against the real one.
    var said: CatalogTrouble?

    /// Whether the machine's agent was followed before whatever is wrong now: it
    /// hands over to a newer one.
    var wasFollowed = false
}

nonisolated extension PlayedCause {
    /// The cause of a standing, on a machine of this system.
    init(of standing: Standing, on system: MachineSystem) {
        self.init()

        switch standing {
        case .connected:
            break

        // The link is there, and the agent's program says nothing yet.
        case .connecting(.agent):
            agent = .holds

        // The engine says no other stage of a connection that is being made.
        case .connecting:
            login = .holds

        case .updating:
            agent = .handsOver
            said = .handingOver
            wasFollowed = true

        case .troubled(let trouble):
            self = PlayedCause(of: trouble, on: system)
        }
    }

    /// The cause of a trouble: every kind is named, so that the compiler asks for a
    /// new one.
    private init(of trouble: Trouble, on system: MachineSystem) {
        self.init()

        switch trouble.kind {
        case .offline:
            fail(with: .offline)

        case .localNetworkDenied:
            fail(with: .localNetworkDenied)

        case .unknownName:
            fail(with: .unknownName)

        // A machine that does not answer, or one that was reached and whose login
        // got no answer.
        case .noAnswer:
            fail(with: trouble.stage == .login ? .tooSlow : .noAnswer)

        case .nothingListens:
            fail(with: .refused)

        case .connectionLost:
            fail(with: .ended(.machineClosed))

        case .noSSHInCommon:
            fail(with: .nothingInCommon)

        case .hostKeyUnknown:
            keptKey = .none

        case .hostKeyChanged:
            keptKey = .other

        case .loginRefused:
            fail(with: .loginRefused)

        case .phoneKeyUnusable:
            fail(with: .keyCannotSign)

        case .tooManySessions:
            refusesToRun = true
            said = .notReached(SessionLaunchError.sessionsRefused.message)

        // The machine's shell does not find the program.
        case .agentMissing:
            agent = .ends(status: 127, said: "sh: zutto-session: not found\n")
            said = system == .mac ? .notInstalled : .programNotFound

        // Nobody listens on the agent's socket. A Linux machine starts its agent
        // then, and says why that failed.
        case .agentNotRunning:
            let why = "zutto-session: its agent could not be started"

            agent = .ends(status: SessionExitStatus.noSession, said: system == .mac ? "" : why + "\n")
            said = system == .mac ? .agentNotRunning : .agentNotStarted(said: why)

        // The program ends without a word.
        case .agentSilent:
            agent = .ends(status: SessionExitStatus.done, said: "")
            said = .noAnswer

        // An agent from before folders: it speaks the first version alone.
        case .agentTooOld:
            agent = .greets(Self.hello(speaking: CatalogVersion(version: 1, minVersion: 1)))
            said = system == .mac ? .olderVersion : .tooOld

        case .thisAppTooOld:
            let next = CatalogVersion.current.version + 1

            agent = .greets(Self.hello(speaking: CatalogVersion(version: next, minVersion: next)))
            said = .otherVersion

        case .agentFailed:
            let reply = CatalogReply.refused(id: nil, trouble.said ?? "the catalog cannot be read")

            agent = .greets(reply)
            said = .refused(status: reply.status ?? 0, message: reply.message ?? "")
        }
    }

    /// The machine does not take the login, for this reason.
    private mutating func fail(with trouble: SSHTrouble) {
        login = .fails(trouble)
        said = Self.said(of: trouble)
    }

    /// What whoever follows a machine's agent says of a way to the machine that
    /// failed: a way that waits for the person, or a machine not reached, each with
    /// the trouble's kind as its word.
    static func said(of trouble: SSHTrouble) -> CatalogTrouble {
        switch SessionLaunchError(trouble) {
        case .needsThePerson(let reason): .needsThePerson(reason)
        case .hostNotReached(let reason): .notReached(reason)
        case let other: .notReached(other.message)
        }
    }

    /// What an agent answers `hello` with that speaks these versions.
    private static func hello(speaking versions: CatalogVersion) -> CatalogReply {
        var reply = CatalogReply.hello(build: nil, pid: 1, executable: "", order: nil, catalog: "")

        reply.catalog = versions

        return reply
    }
}

#endif
