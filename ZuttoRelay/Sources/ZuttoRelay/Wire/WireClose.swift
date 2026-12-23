//
//  WireClose.swift
//  Zutto
//

/// Why a session ends the connection, which it says in its last frame.
///
/// Frozen, with the frame header and `hello`: every version of the protocol ends a
/// connection with a `CLOSE` frame that carries a `reason`. What the reasons are is
/// not. A reason a window does not know means that the session is there and ended
/// this connection, and never that the session is gone: only `terminated` says that.
public nonisolated struct WireClose: Codable, Equatable, Sendable {
    /// The reason by name: `version`, `protocol`, `replaced` or `terminated`. A text
    /// and not a list of cases, so that a newer session can have reasons this build
    /// does not know.
    public var reason: String

    /// What happened, in words for a log.
    public var message: String

    private enum CodingKeys: String, CodingKey {
        case reason, message
    }

    /// The two sides have no version of the protocol in common.
    static let version = "version"

    /// The window sent what the session could not read.
    public static let malformed = "protocol"

    /// Another window connected to the session, which serves one at a time.
    public static let replaced = "replaced"

    /// The session was told to end, with SIGTERM, and its shell with it.
    public static let terminated = "terminated"

    /// The end a session gives the window it served when another one connects.
    package static let replacedByAnotherWindow = WireClose(
        reason: replaced,
        message: "another window connected to the session"
    )

    /// The end a session gives a window that keeps others' windows
    /// (`WireHello.keepsOthers`) while another Zutto's shows it: the same reason as
    /// a window that was replaced, as for the window it is the same, another shows
    /// the session.
    package static let shownByAnotherZutto = WireClose(
        reason: replaced,
        message: "another Zutto's window shows the session"
    )

    /// The end a session gives its window when it is told to end.
    package static let sessionTerminated = WireClose(
        reason: terminated,
        message: "the session was told to end"
    )

    /// The end a session gives a window whose `hello` it cannot agree with.
    package static func versionMismatch(session: WireHello, window: WireHello) -> WireClose {
        WireClose(
            reason: version,
            message: "the session speaks versions \(session.minVersion) to \(session.version), "
                + "the window \(window.minVersion) to \(window.version)"
        )
    }

    /// The end a session gives a window that sent what cannot be read.
    package init(_ error: WireError) {
        reason = Self.malformed
        message = error.message
    }

    init(reason: String, message: String) {
        self.reason = reason
        self.message = message
    }
}
