//
//  AgentUpdateNotice+Text.swift
//  Zutto
//

import Foundation

nonisolated extension AgentUpdateNotice {
    /// What the alert says, under its title: why, each machine with what to do there,
    /// and that nothing is lost meanwhile.
    ///
    /// - Parameter version: This Zutto's version, which the machines need.
    func message(version: String) -> String {
        let lines = machines.map { machine in
            switch machine.kind {
            case .mac: String(localized: "• \(machine.name): update Zutto there to \(version) and open it once.")
            case .linux: String(localized: "• \(machine.name): install zutto-session \(version).")
            }
        }

        return ([String(localized: "This Zutto keeps split tabs and folders with each machine, and needs Zutto \(version) there too.")]
            + lines
            + [String(localized: "Their sessions keep running. Their workspaces are back here once each is updated; then choose Reconnect on its header.")])
            .joined(separator: "\n")
    }
}
