//
//  SSHLimits.swift
//  Zutto
//

/// How long each step of a connection may take. Running a program, proving a
/// connection and asking how a program ended take their limit where they are asked.
public struct SSHLimits: Equatable, Sendable {
    /// Until the machine took the connection. A port that is closed fails at once.
    public var connecting: Duration

    /// From there until the login is done.
    public var login: Duration

    /// How long bytes that were sent to a program may wait to leave. After it the
    /// program is ended, as one whose connection went: nothing is dropped in silence.
    public var write: Duration

    /// How long a program that was closed here may keep its channel. After it the
    /// channel is cut off, whether anybody asks how the program ended or not.
    public var closing: Duration

    public init(
        connecting: Duration = .seconds(10),
        login: Duration = .seconds(10),
        write: Duration = .seconds(10),
        closing: Duration = .seconds(5)
    ) {
        self.connecting = connecting
        self.login = login
        self.write = write
        self.closing = closing
    }
}
