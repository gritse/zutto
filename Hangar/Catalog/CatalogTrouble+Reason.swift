//
//  CatalogTrouble+Reason.swift
//  Hangar
//

import Foundation

nonisolated extension CatalogTrouble {
    /// Why the agent could not be reached, as the end of a sentence that names it:
    /// what this Mac's note and a Mac's header say.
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
            String(localized: "the Mac was not reached (\(said)); if it is on your local network, allow Hangar in System Settings › Privacy & Security › Local Network")

        case .notReached(let said) where said.isEmpty:
            String(localized: "the Mac was not reached")

        case .notReached(let said):
            String(localized: "the Mac was not reached (\(said))")

        case .notInstalled:
            String(localized: "Hangar is not installed there, was never opened there, or background sessions are switched off there")

        case .agentNotRunning:
            String(localized: "Hangar Agent is not running there, or background sessions are switched off there")

        case .otherVersion:
            String(localized: "it speaks another version of Hangar's protocol")

        case .handingOver:
            String(localized: "it is handing its sessions over to a newer Hangar")

        case .linkFailed(let status, let said) where said.isEmpty:
            String(localized: "its link ended with status \(status)")

        case .linkFailed(let status, let said):
            String(localized: "its link ended with status \(status) (\(said))")
        }
    }
}
