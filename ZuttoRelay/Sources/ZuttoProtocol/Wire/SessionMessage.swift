//
//  SessionMessage.swift
//  Zutto
//

/// A message from a session to a window as it is written in JSON, on the control
/// channel: its type by name, and what that type carries, if anything.
///
/// ```json
/// {"processes":{"foreground":4400,"shell":4321},"type":"processes"}
/// ```
///
/// What a type carries may be absent where that says something: no `processes` while
/// no shell runs, and no `code` for a shell that a signal ended. A type this build does
/// not know is read all the same, and then skipped.
nonisolated struct SessionMessage: Codable, Equatable, Sendable {
    /// The types of message a session sends, by their names in a message, written
    /// out so that renaming a case cannot change what travels.
    enum Kind: String, Sendable {
        case hello = "hello"
        case processes = "processes"
        case failedToStart = "failed_to_start"
        case exited = "exited"
        case painted = "painted"
        case detached = "detached"
        case title = "title"
        case programStatus = "program_status"
        case alternateScreen = "alternate_screen"
        case window = "window"
        case directoryReported = "directory_reported"
    }

    var type: String

    var hello: WireHello?
    var processes: ShellProcesses?
    var reason: String?
    var code: Int32?
    var paint: WirePaint?
    var title: String?
    var programStatus: [WireProgramStatus]?
    var active: Bool?
    var zutto: String?

    private enum CodingKeys: String, CodingKey {
        case type, hello, processes, reason, code, paint, title
        case programStatus = "program_status"
        case active, zutto
    }

    init(_ kind: Kind) {
        type = kind.rawValue
    }

    /// The message as its frame.
    var frame: WireFrame {
        WireFrame(.control, payload: WireJSON.encode(self))
    }
}
