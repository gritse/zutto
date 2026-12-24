//
//  RemoteAgentChannel+Ending.swift
//  Zutto
//

import os
import ZuttoProtocol

// What the end of the program that carried a machine's agent says, on the Mac the
// `ssh` that ran it: why the machine was not reached, as the statuses of the agent's
// program have it on the machine's kind, and whether the connection it rode is in
// doubt.

extension RemoteAgentChannel {
    /// Why the agent did not answer `hello`. Only an answer that did not come is
    /// replaced by what `ssh`'s end says: an agent that answered and refused, or
    /// answered what cannot be read, is that, whatever the link exits with after it.
    /// No answer in time with `ssh` still there puts the shared connection in doubt.
    func troubleBeforeHello(_ error: CatalogTrouble, of program: any MachineProgram) async -> CatalogTrouble {
        let ending = await program.ending(within: endLimit)

        doubtTheConnection(after: ending)

        guard error == .noAnswer else {
            return error
        }

        return Self.trouble(of: ending.how, said: ending.said, on: kind) ?? error
    }

    /// Why a connection that was made ended, as `ssh`'s end says it, or `nil` when it
    /// says nothing.
    func troubleAtEnd(of program: any MachineProgram) async -> CatalogTrouble? {
        let ending = await program.ending(within: endLimit)

        logger.notice("The connection to the agent on \"\(self.name, privacy: .public)\" ended (\(String(describing: ending.how), privacy: .public))")
        doubtTheConnection(after: ending)

        return Self.trouble(of: ending.how, said: ending.said, on: kind)
    }

    /// `ssh` itself failed, or its end is not known: the shared connection it rode may
    /// be one whose network is gone, which the next to need it has proven first.
    private func doubtTheConnection(after ending: (how: RemoteEnding, said: String)) {
        if RemoteStatus.putsConnectionInDoubt(ending.how, said: ending.said) {
            connection.doubt()
        }
    }

    /// What the way `ssh` ended says of the agent, as the program's statuses have
    /// it on the machine's kind, or `nil` when it says nothing: it ended because its
    /// input did, or how it ended is not known.
    nonisolated static func trouble(of ending: RemoteEnding, said: String, on kind: RemoteMachineKind = .mac) -> CatalogTrouble? {
        switch ending {
        case .exited(SessionExitStatus.done), .unknown:
            nil

        case .exited(let status) where RemoteStatus.cannotRunTheProgram(status, said: said):
            kind == .mac ? .notInstalled : .programNotFound

        case .exited(SessionExitStatus.usage) where kind == .linux:
            .tooOld

        case .exited(SessionExitStatus.noSession):
            kind == .mac ? .agentNotRunning : .agentNotStarted(said: AgentStartWords.why(in: RemoteStatus.reason(in: said), name: DaemonProgram.linkName))

        case .exited(SessionExitStatus.noAnswer), .exited(CatalogReply.handingOverStatus):
            .handingOver

        case .exited(RemoteStatus.sshFailed), .cutShort:
            .notReached(RemoteStatus.reason(in: said))

        case .exited(let status):
            .linkFailed(status: status, said: RemoteStatus.reason(in: said))
        }
    }
}
