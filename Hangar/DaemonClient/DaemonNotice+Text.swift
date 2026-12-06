//
//  DaemonNotice+Text.swift
//  Hangar
//

import Foundation

// What the person is told while the daemon is not in use, in words.

extension DaemonNotice {
    /// What the warning's button is called, and says to whoever points at it.
    static let title = String(localized: "Sessions do not run in the background")

    /// What is the matter, and what it means for the sessions that are started now.
    var message: String {
        switch trouble {
        case .needsApproval:
            String(localized: "Background activity is off for Hangar. Sessions started now end when Hangar quits. Turn Hangar on under System Settings ▸ General ▸ Login Items & Extensions.")

        case .failed(let reason):
            String(localized: "Hangar's background agent is not in use (the system refused it: \(reason)). Sessions started now are started by Hangar itself, and Force Quit ends them.")

        case .otherBuild:
            String(localized: "Hangar's background agent is not in use (it is another build of Hangar, and did not start again). Sessions started now are started by Hangar itself, and Force Quit ends them.")

        case .otherCopy:
            String(localized: "Hangar's background agent is not in use (another copy of Hangar has it). Sessions started now are started by Hangar itself, and Force Quit ends them.")

        case .noAnswer:
            String(localized: "Hangar's background agent is not in use (it does not answer). Sessions started now are started by Hangar itself, and Force Quit ends them.")
        }
    }
}
