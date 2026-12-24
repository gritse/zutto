//
//  SSHConnecting.swift
//  Zutto
//

/// What makes a connection to a machine: the one over the network (`SSHConnector`),
/// or one a test plays.
public protocol SSHConnecting: Sendable {
    /// Connects to the machine, checks its host key against the one that was kept, and
    /// logs in with the key. Each step has its limit (`SSHLimits`), so it always
    /// answers.
    ///
    /// No login is asked of a machine whose host key is not the kept one, so neither
    /// the user's name nor the key is sent to it: a machine without a kept key ends
    /// the attempt with the key it showed (`SSHTrouble.unknownHostKey`), and is
    /// connected to again once that key was kept.
    ///
    /// A task that is cancelled meanwhile ends the attempt and its connection.
    ///
    /// - Throws: The first thing that kept it from working, or `cancelled`.
    func link(to server: SSHServer, as signer: SSHSigner, limits: SSHLimits) async throws(SSHTrouble) -> any SSHLink
}
