//
//  SessionProcess+EndCommand.swift
//  Hangar
//

import Foundation

// `hangar-session end`: telling the session behind a socket to end, shell included,
// without speaking the protocol to it (`SessionSocket+Ending.swift`).
//
// On the same Mac the app tells a session so itself. This is for a session on another
// machine, which the app reaches through `ssh` alone: one that no window can tell to
// end, and one the app leaves for good. A person ends a session by hand with it too.
//
// How a session then comes to its end is in `SessionProcess+Ending.swift`.

nonisolated extension SessionProcess {
    /// Tells the session that listens at a path to end, and prints which process
    /// that was, on a line. It does not wait for the session's end, which follows
    /// within a moment: its window is told, its shell ended and its socket removed.
    ///
    /// - Parameter name: What the program calls itself in what it prints.
    /// - Returns: The status to exit with (`SessionExitStatus`): `noSession` when
    ///   nothing listens there, which whoever wanted the session gone takes as done.
    static func end(socket path: String, name: String) -> Int32 {
        do throws(SessionSocketError) {
            let pid = try SessionSocket.tellSessionToEnd(at: path)

            answer("\(pid)\n")

            return SessionExitStatus.done
        } catch .noSession {
            say("\(name): no session listens on \(path)\n")

            return SessionExitStatus.noSession
        } catch .noAnswer {
            say("\(name): the session on \(path) does not answer, and could not be told to end\n")

            return SessionExitStatus.noAnswer
        } catch .notOurs {
            say("\(name): what listens on \(path) is another user's, and is left alone\n")

            return SessionExitStatus.notOurs
        } catch {
            say("\(name): \(error.message)\n")

            return SessionExitStatus.systemFailure
        }
    }
}
