//
//  SessionCommand.swift
//  Hangar
//

/// What `hangar-session` is asked to do, as its command line says it.
///
/// ```
/// hangar-session start <socket>
/// hangar-session serve <socket>
/// hangar-session connect <socket>
/// ```
///
/// A socket is named by its absolute path: a session changes to the root folder, and a
/// path that depends on where the program was started would name another file there.
nonisolated enum SessionCommand: Equatable, Sendable {
    /// Start a session that listens on the socket, cut loose from whoever asks, and
    /// return once it listens. This is what the app runs, and what a remote host is
    /// asked to run (0.5).
    case start(socket: String)

    /// Be the session: listen on the socket, and serve one window after another.
    /// Only `start` runs it.
    ///
    /// - Parameter readyDescriptor: A descriptor `start` handed down, on which the
    ///   session says that it listens, or why it cannot. Without one it serves in
    ///   the foreground, as started by hand to look at it.
    case serve(socket: String, readyDescriptor: Int32?)

    /// Pass bytes between the standard input and output and a session's socket: what
    /// carries the protocol to a session on another host, through `ssh` (0.5).
    case connect(socket: String)

    /// Serve one window over the standard input and output, and end with it.
    case stdio

    /// What the program prints when it is started any other way.
    static let usage = """
        usage: hangar-session start <socket>
               hangar-session serve <socket>
               hangar-session connect <socket>

        """

    /// The option `start` hands the session the descriptor with.
    static let readyOption = "--ready-fd"

    /// Reads a command line.
    ///
    /// - Parameter arguments: The command line, with the program's own name first.
    /// - Returns: `nil` for anything that is not one of the commands, also for a
    ///   socket whose path is not absolute.
    init?(arguments: [String]) {
        let words = Array(arguments.dropFirst())

        guard let command = words.first else {
            return nil
        }

        if command == "stdio", words.count == 1 {
            self = .stdio

            return
        }

        guard words.count >= 2, words[1].hasPrefix("/") else {
            return nil
        }

        let socket = words[1]
        let options = Array(words.dropFirst(2))

        switch (command, options.count) {
        case ("start", 0):
            self = .start(socket: socket)

        case ("connect", 0):
            self = .connect(socket: socket)

        case ("serve", 0):
            self = .serve(socket: socket, readyDescriptor: nil)

        case ("serve", 2):
            guard options[0] == Self.readyOption, let descriptor = Int32(options[1]), descriptor >= 0 else {
                return nil
            }

            self = .serve(socket: socket, readyDescriptor: descriptor)

        default:
            return nil
        }
    }

    /// The socket the command is about, if it is about one.
    var socket: String? {
        switch self {
        case .start(let socket), .serve(let socket, _), .connect(let socket):
            socket

        case .stdio:
            nil
        }
    }
}
