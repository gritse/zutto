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
        case .failed(let reason):
            String(localized: "Hangar Agent is not in use (\(reason)). Sessions started now are started by Hangar itself, and Force Quit ends them.")

        case .otherBuild:
            String(localized: "Hangar Agent is not in use (another program answers in its place). Sessions started now are started by Hangar itself, and Force Quit ends them.")

        case .noAnswer:
            String(localized: "Hangar Agent is not in use (it does not answer). Sessions started now are started by Hangar itself, and Force Quit ends them.")
        }
    }
}
