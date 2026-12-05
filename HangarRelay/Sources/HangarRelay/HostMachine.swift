//
//  HostMachine.swift
//  Hangar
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
