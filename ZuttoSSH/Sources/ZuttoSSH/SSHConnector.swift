//
//  SSHConnector.swift
//  Zutto
//

/// Connections over the network: the system's (Network.framework) carries them, and
/// apple/swift-nio-ssh speaks SSH on it.
public struct SSHConnector: SSHConnecting {
    public init() {}

    public func link(to server: SSHServer, as signer: SSHSigner, limits: SSHLimits) async throws(SSHTrouble) -> any SSHLink {
        try await LiveLink.open(to: server, as: signer, limits: limits)
    }
}
