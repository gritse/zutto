//
//  RemoteStatus+Said.swift
//  Zutto
//

import Foundation

nonisolated extension RemoteStatus {
    /// What a person does when `ssh` found no route to a machine on the local
    /// network: macOS asks about Local Network for Zutto itself, whose `ssh` reaches
    /// the machines in the list, and a refusal looks like no route.
    static var localNetworkHint: String {
        String(localized: "If the machine is on your local network, allow Zutto in System Settings › Privacy & Security › Local Network, then choose Reconnect.")
    }

    /// Whether `ssh` said the machine refused one more session on the shared connection.
    static func isSessionRefused(_ said: String) -> Bool {
        said.contains("Session open refused by peer")
    }

    /// Whether `ssh` said there is no route to the machine: on a Mac, what a refused
    /// Local Network access looks like too.
    static func saysNoRoute(_ said: String) -> Bool {
        said.contains("No route to host")
    }

    /// A loss as the tab of a machine of a kind has it, whose `attach` runs the
    /// agent's program: no program there, or one that does not know the word, is
    /// the agent's, to install or update there as that kind has it.
    static func ofTheAgent(_ loss: SessionLoss, on kind: RemoteMachineKind) -> SessionLoss {
        switch loss {
        case .couldNotReach(.toolMissing), .couldNotReach(.toolNotRunnable): .couldNotReach(.agentMissing(kind))
        case .couldNotReach(.toolTooOld): .couldNotReach(.agentTooOld(kind))
        default: loss
        }
    }
}
