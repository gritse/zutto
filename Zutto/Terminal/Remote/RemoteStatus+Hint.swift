//
//  RemoteStatus+Hint.swift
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
}
