//
//  SSHServer.swift
//  Zutto
//

/// Where a machine is, who logs in there, and which host key it has to show.
public struct SSHServer: Equatable, Sendable {
    public var host: String
    public var port: Int
    public var user: String

    /// The host key that was kept for the machine, or none: then no login is made,
    /// and the attempt ends with the key the machine showed.
    public var hostKey: SSHHostKey?

    public init(host: String, port: Int = 22, user: String, hostKey: SSHHostKey?) {
        self.host = host
        self.port = port
        self.user = user
        self.hostKey = hostKey
    }
}
