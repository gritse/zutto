//
//  SavedSession.swift
//  Hangar
//

/// The session a tab runs in, as it is kept between launches: enough to find the
/// session's socket again, and what the person had seen of the program in it. The
/// socket's path is not kept: it is put together when the app runs, from the user's
/// temporary folder as it is then.
nonisolated struct SavedSession: Codable, Equatable, Sendable {
    /// The session's id, a UUID as text: the name of its socket.
    var id: String

    /// The name of the folder the socket is in, inside the user's temporary folder:
    /// `hangar` for a session a release build started, `hangar-debug` for a debug
    /// build's. So a build finds a session the other build started.
    var folder: String

    /// The machine the session is on, by its name in the person's list, which is the
    /// machine of the tab's workspace. Left out for a session on this Mac. A session
    /// whose machine is not its workspace's is not the tab's, and is not read: only a
    /// file changed by hand has one.
    var machine: String?

    /// What the program in the tab had come to, when the person had seen it: `done`
    /// or `failed`. The next launch finds the program as its session kept it, and
    /// marks the tab only when that is something the person has not seen. Left out
    /// when there is nothing they had seen.
    var seen: String?
}
