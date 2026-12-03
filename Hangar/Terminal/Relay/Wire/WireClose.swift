//
//  WireClose.swift
//  Hangar
//

/// Why a session ends the connection, which it says in its last frame.
nonisolated struct WireClose: Codable, Equatable, Sendable {
    /// The reason by name: `version` or `protocol`. A text and not a list of cases,
    /// so that a newer session can have reasons this build does not know.
    var reason: String

    /// What happened, in words for a log.
    var message: String

    private enum CodingKeys: String, CodingKey {
        case reason, message
    }

    /// The two sides have no version of the protocol in common.
    static let version = "version"

    /// The window sent what the session could not read.
    static let malformed = "protocol"

    /// The end a session gives a window whose `hello` it cannot agree with.
    static func versionMismatch(session: WireHello, window: WireHello) -> WireClose {
        WireClose(
            reason: version,
            message: "the session speaks versions \(session.minVersion) to \(session.version), "
                + "the window \(window.minVersion) to \(window.version)"
        )
    }

    /// The end a session gives a window that sent what cannot be read.
    init(_ error: WireError) {
        reason = Self.malformed
        message = error.message
    }

    init(reason: String, message: String) {
        self.reason = reason
        self.message = message
    }
}
