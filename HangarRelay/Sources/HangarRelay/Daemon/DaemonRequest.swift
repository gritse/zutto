//
//  DaemonRequest.swift
//  Hangar
//

/// What the daemon is asked, as it is written: one line of JSON, one for each
/// connection.
///
/// ```
/// {"ask":"hello"}
/// {"ask":"start","socket":"/var/folders/…/T/hangar/8F3A1C02-…"}
/// {"ask":"sessions"}
/// ```
///
/// A daemon outlives the app that started it, and an update of the app leaves it
/// running from its own copy: so a newer app asks an older daemon, and what they say
/// to each other keeps its meaning for good. A newer app asks an older daemon only
/// `hello` and `sessions`: its sessions are started by its own agent's daemon.
///
/// A field that is not known is skipped, and an `ask` that is not known is answered
/// with the status for it: an app that asks an older daemon `sessions` takes that
/// for a daemon that holds sessions.
public nonisolated struct DaemonRequest: Codable, Equatable, Sendable {
    /// What is asked for.
    public let ask: String

    /// With `start`: the absolute path of the socket the new session listens on. It
    /// is all a request can say about a session: what is started is always the
    /// daemon's own program.
    public var socket: String?

    public static let helloWord = "hello"
    public static let startWord = "start"
    public static let sessionsWord = "sessions"

    /// Who are you? Answered with the daemon's build and where its program is.
    public static let hello = DaemonRequest(ask: helloWord)

    /// Start a session that listens on this socket, and answer once it does.
    public static func start(socket: String) -> DaemonRequest {
        DaemonRequest(ask: startWord, socket: socket)
    }

    /// How many sessions do you hold? The processes, but the daemon, that run the
    /// daemon's own program (the one `hello` names, with its links followed) with
    /// the words of a session, `session serve`, after it: those it started and those
    /// a daemon of the same copy started before it, which run on after it ended as
    /// nobody's children. A fallback session the app started from the agent inside
    /// it runs another program, and is not counted. What this means is part of the
    /// protocol: an app removes a copy whose daemon says 0.
    public static let sessions = DaemonRequest(ask: sessionsWord)

    private enum CodingKeys: String, CodingKey {
        case ask
        case socket
    }
}
