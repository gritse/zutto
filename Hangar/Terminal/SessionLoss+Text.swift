//
//  SessionLoss+Text.swift
//  Hangar
//

import Foundation

// What the person is told when a tab's session is gone. It is worded here, on the side
// with the window: the session side says nothing to the person.

extension SessionLoss {
    /// What the tab says in its terminal.
    var message: String {
        switch self {
        case .couldNotStart(let reason):
            String(localized: "This tab's session could not be started: \(reason)")

        case .connectionLost:
            String(localized: "This tab's session ended unexpectedly. Close the tab and open a new one.")

        case .otherVersion:
            String(localized: "This tab's session speaks another version of Hangar's session protocol.")
        }
    }
}
