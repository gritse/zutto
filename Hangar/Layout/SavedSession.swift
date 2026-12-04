//
//  SavedSession.swift
//  Hangar
//

/// The session a tab runs in, as it is kept between launches: enough to find the
/// session's socket again. The socket's path is not kept: it is put together when the
/// app runs, from the user's temporary folder as it is then.
nonisolated struct SavedSession: Codable, Equatable, Sendable {
    /// The session's id, a UUID as text: the name of its socket.
    var id: String

    /// The name of the folder the socket is in, inside the user's temporary folder:
    /// `hangar` for a session a release build started, `hangar-debug` for a debug
    /// build's. So a build finds a session the other build started.
    var folder: String
}
