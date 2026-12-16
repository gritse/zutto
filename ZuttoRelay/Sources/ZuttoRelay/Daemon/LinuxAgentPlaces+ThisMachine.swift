//
//  LinuxAgentPlaces+ThisMachine.swift
//  Zutto
//

import Foundation

// The places of this machine's agent, read from the system, and the folder of its
// sockets made for this user alone.

public nonisolated extension LinuxAgentPlaces {
    /// The places of an agent of this kind on the machine this process runs on: the
    /// home folder the environment says, else the account's, as a session's shell
    /// has it (`HostMachine.home`), this user, and the machine's id
    /// (`Platform.machineID`), else its host's name.
    static func ofThisMachine(kind: AgentKind) -> LinuxAgentPlaces {
        LinuxAgentPlaces(
            home: HostMachine.thisOne.home,
            uid: getuid(),
            machine: machine(id: Platform.machineID, hostName: Platform.hostName),
            kind: kind
        )
    }

    /// Makes the folder of the sockets, and the user's folder it is in, each for this
    /// user alone, as a session makes its socket's folder: one that is there has to
    /// be this user's and nobody else's to use, and is never changed.
    ///
    /// - Returns: Why it cannot be used, or `nil` when it can.
    func prepareSocketFolder() -> String? {
        do throws(SessionSocketError) {
            try SessionListener.prepareFolder(of: socketFolder)
            try SessionListener.prepareFolder(of: agentSocket)
        } catch {
            return "\(socketFolder): \(error.message)"
        }

        return nil
    }

    /// Keeps the system's cleaner of temporary files away from the folder of the
    /// sockets for as long as the descriptor this returns is open
    /// (`Platform.holdAgainstCleaners`).
    @discardableResult
    func holdAgainstCleaners() -> Int32? {
        Platform.holdAgainstCleaners(socketFolder)
    }
}
