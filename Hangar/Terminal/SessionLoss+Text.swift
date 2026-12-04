//
//  SessionLoss+Text.swift
//  Hangar
//

import Darwin
import Foundation

// What the person is told when a tab's session is gone. It is worded here, on the side
// with the window: the session side says nothing to the person, and what goes wrong
// arrives as a value.

extension SessionLoss {
    /// What the tab says in its terminal.
    var message: String {
        switch self {
        case .couldNotStart(let error):
            String(localized: "This tab's session could not be started: \(Self.reason(of: error))")

        case .connectionLost:
            String(localized: "This tab's session ended unexpectedly. Close the tab and open a new one.")

        case .otherVersion:
            String(localized: "This tab's session speaks another version of Hangar's session protocol.")
        }
    }

    /// Why no session process could be started, as the end of the sentence that says so.
    private static func reason(of error: SessionLaunchError) -> String {
        switch error {
        case .missingExecutable:
            String(localized: "The program hangar-session is missing from the app.")

        case .pipes(let code):
            String(localized: "No pipe could be made (\(String(cString: strerror(code)))).")

        // The system's own words, in the person's language already.
        case .spawn(let reason):
            reason
        }
    }
}
