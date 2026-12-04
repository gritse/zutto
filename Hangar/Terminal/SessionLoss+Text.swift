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

        case .sessionEnded:
            String(localized: "This tab's session ended unexpectedly. Close the tab and open a new one.")

        // Shown only for a session that goes missing while the app runs: at launch
        // a session that is gone is replaced by a new one, and nothing is said.
        case .unreachable:
            String(localized: "This tab's session could not be reached.")

        case .protocolError:
            String(localized: "This tab's session cannot be spoken to. Closing the tab ends it.")

        case .otherVersion:
            String(localized: "This tab's session speaks another version of Hangar's session protocol. Closing the tab ends it.")

        case .replaced:
            String(localized: "This tab's session is now shown in another Hangar. Closing this tab leaves it running.")
        }
    }

    /// Why no session could be started, as the end of the sentence that says so. What
    /// the session's program said itself is in the log, and not here: it is not
    /// worded for the person.
    private static func reason(of error: SessionLaunchError) -> String {
        switch error {
        case .missingExecutable:
            String(localized: "The program hangar-session is missing from the app.")

        case .pathTooLong:
            String(localized: "Its socket's path is too long.")

        case .pipes(let code):
            String(localized: "No pipe could be made (\(String(cString: strerror(code)))).")

        // The system's own words, in the person's language already.
        case .spawn(let reason):
            reason

        case .startFailed(let status, _):
            String(localized: "The session's program ended with status \(status).")

        case .timedOut:
            String(localized: "The session's program did not answer in time.")

        case .unreachable(let code):
            String(localized: "The session could not be reached (\(String(cString: strerror(code)))).")
        }
    }
}
