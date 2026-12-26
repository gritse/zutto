//
//  MachineSystem+Requirement.swift
//  Zutto
//

import Foundation
import ZuttoEngine

extension MachineSystem {
    /// What has to be ready on a machine of this kind before it can be reached.
    var requirement: LocalizedStringResource {
        switch self {
        case .mac: "On the Mac, open Zutto once and turn on Remote Login in System Settings > General > Sharing."
        case .linux: "On the machine, install zutto-session and have an SSH server running."
        }
    }
}
