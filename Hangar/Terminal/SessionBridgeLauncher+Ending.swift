//
//  SessionBridgeLauncher+Ending.swift
//  Hangar
//

import Foundation
import os

// How a program that carried the session protocol ended, and what the log says of it.

extension SessionBridgeLauncher {
    /// How a process that has ended did.
    static func end(of process: Process) -> SessionChildEnd {
        switch process.terminationReason {
        case .uncaughtSignal:
            .signalled(process.terminationStatus)

        default:
            .exited(process.terminationStatus)
        }
    }

    /// Says in the log how the program ended. One that ends with a status that is
    /// ordinary for it went as such a program goes: the connection through it was
    /// over, and what that meant is said by whoever judges it.
    func log(_ end: SessionChildEnd, of pid: pid_t, for name: String) {
        switch end {
        case .exited(let status) where ordinaryStatuses.contains(status):
            logger.notice("\(name, privacy: .public), process \(pid), ended with status \(status)")

        case .exited(let status):
            logger.error("\(name, privacy: .public), process \(pid), ended with status \(status)")

        case .signalled(let signal):
            logger.error("\(name, privacy: .public), process \(pid), was ended by signal \(signal)")
        }
    }
}
