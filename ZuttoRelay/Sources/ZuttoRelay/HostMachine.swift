//
//  HostMachine.swift
//  Zutto
//

/// The machine a session runs on, as the choosing of its shell sees it (`HostShell`):
/// the session's own environment, the account it runs as, and which programs can be
/// run. A value, so that the choosing asks the system nothing itself.
nonisolated struct HostMachine: Sendable {
    /// The environment of the session's own process.
    var environment: [String: String]

    /// The account the session runs as, or `nil` when the machine's list of
    /// accounts has none for it.
    var account: HostAccount?

    /// Whether the file at a path is a program this user can run.
    var canRun: @Sendable (String) -> Bool
}

nonisolated extension HostMachine {
    /// The home folder: where the environment says it is, or else where the account
    /// has it, or else the root folder, which every machine has.
    var home: String {
        if let home = environment["HOME"], home.hasPrefix("/") {
            return home
        }

        if let home = account?.home, home.hasPrefix("/") {
            return home
        }

        return "/"
    }
}
