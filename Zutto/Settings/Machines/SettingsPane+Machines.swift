//
//  SettingsPane+Machines.swift
//  Zutto
//

import Foundation

nonisolated extension SettingsPane {
    /// The machines of `remotes.json`, which is a file of its own: none of it is a setting.
    static let machines = SettingsPane(title: "Machines", symbol: "server.rack", content: .machines)
}
