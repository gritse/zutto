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
/// {"ask":"restart"}
/// ```
///
/// This is what an app speaks to a daemon of another version, which an update leaves
/// running: the line, `hello` and `restart` keep their meaning for good, so that any
/// app can find out that the daemon is another build and have it start again. A field
/// that is not known is skipped, and an `ask` that is not known is answered with the
/// status for it.
nonisolated struct DaemonRequest: Codable, Equatable, Sendable {
    /// What is asked for.
    let ask: String

    /// With `start`: the absolute path of the socket the new session listens on. It
    /// is all a request can say about a session: what is started is always Hangar's
    /// own program.
    var socket: String?

    static let helloWord = "hello"
    static let startWord = "start"
    static let restartWord = "restart"

    /// Who are you? Answered with the daemon's build and where its program is.
    static let hello = DaemonRequest(ask: helloWord)

    /// Start a session that listens on this socket, and answer once it does.
    static func start(socket: String) -> DaemonRequest {
        DaemonRequest(ask: startWord, socket: socket)
    }

    /// Exit, so that the system starts the daemon again from the program that is
    /// in the app now. The sessions it started run on.
    static let restart = DaemonRequest(ask: restartWord)

    private enum CodingKeys: String, CodingKey {
        case ask
        case socket
    }
}
