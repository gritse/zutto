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
/// A daemon outlives the app that registered it, and an update replaces the app under
/// it. So two versions meet here, both ways round, and what they say to each other
/// keeps its meaning for good:
///
/// - **The line itself, `hello` with `build` and `executable`, and `restart`:** an app
///   finds out with them that the daemon is another build, and has it start again.
/// - **`start` with `socket`, answered with `status` and `pid`:** an app that was
///   replaced while it runs asks the daemon of the newer build for its sessions.
/// - **`session serve <socket> --ready-fd N` and the one line a session says on that
///   descriptor** (`SessionCommand`, `SessionReadiness`): a daemon that still runs the
///   older program starts the program that is at the path now, the newer one.
///
/// A field that is not known is skipped, and an `ask` that is not known is answered
/// with the status for it, after which the app starts that session itself.
public nonisolated struct DaemonRequest: Codable, Equatable, Sendable {
    /// What is asked for.
    public let ask: String

    /// With `start`: the absolute path of the socket the new session listens on. It
    /// is all a request can say about a session: what is started is always Hangar's
    /// own program.
    public var socket: String?

    public static let helloWord = "hello"
    public static let startWord = "start"
    public static let restartWord = "restart"

    /// Who are you? Answered with the daemon's build and where its program is.
    public static let hello = DaemonRequest(ask: helloWord)

    /// Start a session that listens on this socket, and answer once it does.
    public static func start(socket: String) -> DaemonRequest {
        DaemonRequest(ask: startWord, socket: socket)
    }

    /// Exit, so that the system starts the daemon again from the program that is
    /// in the app now. The sessions it started run on.
    public static let restart = DaemonRequest(ask: restartWord)

    private enum CodingKeys: String, CodingKey {
        case ask
        case socket
    }
}
