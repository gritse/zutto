//
//  SessionLoss+Text.swift
//  Zutto
//

import Darwin
import Foundation

// What the person is told when a tab's session is gone. It is worded here, on the side
// with the window: the session side says nothing to the person, and what goes wrong
// arrives as a value.

extension SessionLoss {
    /// What the tab says in its terminal.
    ///
    /// - Parameter onThisMac: Whether the tab's session is on this Mac. What the
    ///   person can do about a loss differs: only a tab on another machine can be
    ///   tried again, with a command the menu has for it alone.
    func message(onThisMac: Bool) -> String {
        switch self {
        case .couldNotStart(let error) where error.isAboutAnotherMachine:
            String(localized: "This tab's session could not be started: \(Self.reason(of: error)) Choose Reconnect Tab to try again.")

        case .couldNotStart(let error):
            String(localized: "This tab's session could not be started: \(Self.reason(of: error))")

        case .couldNotReach(let error):
            String(localized: "This tab's session could not be reached: \(Self.reason(of: error)) If it was running, it still is. Choose Reconnect Tab to try again.")

        case .connectionLost:
            String(localized: "The connection to this tab's machine was lost. Its session keeps running there. Choose Reconnect Tab to connect again.")

        case .noAnswer where onThisMac:
            String(localized: "This tab's session does not answer. Closing the tab ends it.")

        case .noAnswer:
            String(localized: "This tab's session does not answer. It is left running. Choose Reconnect Tab to try again.")

        case .sessionEnded:
            String(localized: "This tab's session ended unexpectedly. Close the tab and open a new one.")

        // Shown only for a session that goes missing while the app runs: at launch
        // a session that is gone is replaced by a new one, and nothing is said.
        case .unreachable:
            String(localized: "This tab's session could not be reached.")

        case .protocolError:
            String(localized: "This tab's session cannot be spoken to. Closing the tab ends it.")

        case .otherVersion:
            String(localized: "This tab's session speaks another version of Zutto's session protocol. Closing the tab ends it.")

        case .replaced:
            String(localized: "This tab's session is now shown in another Zutto. Closing this tab leaves it running.")
        }
    }

    /// Why no session could be started or reached, as the end of the sentence that
    /// says so, and a sentence itself. What the session's program said is in the log,
    /// and not here: it is not worded for the person. What `ssh` said is here, as it
    /// said it: it is what the person looks up, and what tells them whether ssh has
    /// to ask them something.
    private static func reason(of error: SessionLaunchError) -> String {
        switch error {
        case .missingExecutable:
            String(localized: "Zutto does not know where its own program is.")

        case .pathTooLong:
            String(localized: "Its socket's path is too long.")

        case .pipes(let code):
            String(localized: "No pipe could be made (\(String(cString: strerror(code)))).")

        // The system's own words, in the person's language already.
        case .spawn(let reason):
            reason

        case .startFailed(let status, _):
            String(localized: "Starting it ended with status \(status).")

        case .timedOut:
            String(localized: "Starting it took too long.")

        case .unreachable(let code):
            String(localized: "The session could not be reached (\(String(cString: strerror(code)))).")

        case .hostNotReached(let reason) where RemoteStatus.saysNoRoute(reason):
            String(localized: "The machine was not reached (\(reason)). \(RemoteStatus.localNetworkHint)")

        case .hostNotReached(let reason) where reason.isEmpty:
            String(localized: "The machine was not reached. If ssh has to ask for a password or about the machine's key, choose Log In… on the machine in the sidebar.")

        case .hostNotReached(let reason):
            String(localized: "The machine was not reached (\(reason)). If ssh has to ask for a password or about the machine's key, choose Log In… on the machine in the sidebar.")

        case .toolMissing:
            String(localized: "The program zutto-session was not found on the machine. Copy it there, into a folder on the PATH that a command run through ssh sees.")

        case .toolNotRunnable:
            String(localized: "The program zutto-session on the machine cannot be run there. It may be the build for another kind of processor.")

        case .toolTooOld:
            String(localized: "The program zutto-session on the machine is older than this Zutto needs. Copy the one that came with this Zutto there.")

        case .remoteFailed(let command, let status):
            String(localized: "On the machine, zutto-session \(command) ended with status \(status).")

        case .sessionsRefused:
            String(localized: "The machine's ssh server refused one more session for its tabs (MaxSessions in its sshd_config). Close or switch away from some of the machine's tabs, or raise MaxSessions there.")

        case .agentMissing(.mac):
            String(localized: "Zutto was not found on the Mac: it is not installed there, was never opened there, or background sessions are switched off there.")

        case .agentMissing(.linux):
            String(localized: "The program zutto-session was not found on the machine. Install it from \(ReleasePage.ofThisApp.url) into a folder on the PATH of a command run through ssh, or into ~/.local/bin.")

        case .agentTooOld(.mac):
            String(localized: "Zutto on the Mac is older than this Zutto needs. Update it there.")

        case .agentTooOld(.linux):
            String(localized: "The program zutto-session on the machine is older than this Zutto needs. Install the current one from \(ReleasePage.ofThisApp.url).")
        }
    }
}
