//
//  CatalogTrouble+Reason.swift
//  Zutto
//

import Foundation

nonisolated extension CatalogTrouble {
    /// Why the agent could not be reached, as the end of a sentence that names it:
    /// what this Mac's note and a machine's header say.
    var reason: String {
        switch self {
        case .notListening(let reason):
            String(localized: "nobody listens on its socket (\(reason))")

        case .noAnswer:
            String(localized: "it did not answer")

        case .unreadable:
            String(localized: "what it answered cannot be read")

        case .refused(let status, let message):
            String(localized: "it refused the connection with status \(status): \(message)")

        case .connectionEnded:
            String(localized: "it ended the connection")

        case .noReply:
            String(localized: "it stopped answering")

        case .notReached(let said) where RemoteStatus.saysNoRoute(said):
            String(localized: "the machine was not reached (\(said)); if it is on your local network, allow Zutto in System Settings › Privacy & Security › Local Network")

        case .notReached(let said) where said.isEmpty:
            String(localized: "the machine was not reached")

        case .notReached(let said):
            String(localized: "the machine was not reached (\(said))")

        // Never said on the Mac, whose `ssh` asks the person itself (Log In…): only a
        // way to a machine that keeps such a question for the person says it.
        case .needsThePerson(let said) where said.isEmpty:
            String(localized: "connecting to the machine needs you first")

        case .needsThePerson(let said):
            String(localized: "connecting to the machine needs you first (\(said))")

        case .notInstalled:
            String(localized: "Zutto is not installed there, was never opened there, or background sessions are switched off there")

        case .agentNotRunning:
            String(localized: "Zutto Agent is not running there, or background sessions are switched off there")

        case .otherVersion:
            String(localized: "Zutto there is newer than this one: update this Zutto")

        case .olderVersion:
            String(localized: "Zutto there is older than this one: update Zutto on that Mac and open it once")

        case .handingOver:
            String(localized: "it is handing its sessions over to a newer Zutto")

        case .linkFailed(let status, let said) where said.isEmpty:
            String(localized: "the command that reaches it ended with status \(status)")

        case .linkFailed(let status, let said):
            String(localized: "the command that reaches it ended with status \(status) (\(said))")

        case .programNotFound:
            String(localized: "zutto-session was not found there, or cannot be run (the build for another kind of processor?). Install it from \(ReleasePage.ofThisApp.url) into a folder on the PATH of a command run through ssh, or into ~/.local/bin. If the machine is a Mac, choose Mac for it in Settings ▸ Machines")

        case .tooOld:
            String(localized: "zutto-session there is older than this Zutto needs. Install the current one from \(ReleasePage.ofThisApp.url)")

        case .agentNotStarted(let said) where said.isEmpty:
            String(localized: "it could not be started")

        case .agentNotStarted(let said):
            String(localized: "it could not be started (\(said))")
        }
    }
}
