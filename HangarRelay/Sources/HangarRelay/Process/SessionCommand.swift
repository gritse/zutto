//
//  SessionCommand.swift
//  Hangar
//

/// What `hangar-session` is asked to do, as its command line says it.
///
/// ```
/// hangar-session start <session>
/// hangar-session serve <session>
/// hangar-session connect <session>
/// hangar-session end <session>
/// ```
///
/// A session is asked for by the absolute path of its socket, or by a name, which
/// stands for the socket of that name in the folder of the user's sessions
/// (`SessionFolder`). The app asks by path, because it keeps a folder for each of its
/// builds. A name is for whoever cannot know the path: the app on another machine,
/// through `ssh`. A path that is not absolute is neither: a session changes to the
/// root folder, and a path that depends on where the program was started would name
/// another file there.
///
/// The name is made a path when the command line is read, and everything after that
/// has a path.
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
    case serve(socket: String, readyDescriptor: Int32?, shell: HolderShell? = nil)

    /// Pass bytes between the standard input and output and a session's socket: what
    /// carries the protocol to a session on another host, through `ssh` (0.5).
    case connect(socket: String)

    /// Tell the session that listens on the socket to end, shell included, without
    /// speaking the protocol to it. This is what ends a session on another machine
    /// that no window can tell to end, and what a person ends one by hand with.
    case end(socket: String)

    /// What `hangar-session` prints when it is started any other way.
    static let usage = usage(of: SessionProgram.toolName)

    /// What a program of this name prints when it is started any other way: the
    /// tool, or Hangar Agent's program asked with a word before the command
    /// (`SessionProgram`).
    static func usage(of name: String) -> String {
        let indent = String(repeating: " ", count: "usage: ".count)

        return """
            usage: \(name) start <session>
            \(indent)\(name) serve <session>
            \(indent)\(name) connect <session>
            \(indent)\(name) end <session>

            <session> is the absolute path of the session's socket, or a name: at most
            \(SessionFolder.maxNameLength) letters, digits, ".", "_" and "-", with no dot at the start. A name stands
            for the socket of that name in
              \(SessionFolder.usual)
            or in the folder that \(SessionFolder.variable) names by its absolute path.

            """
    }

    /// The option `start` hands the session the descriptor with.
    static let readyOption = "--ready-fd"

    /// The word after `--ready-fd N` that says the session takes watchers
    /// (`WireFeature.watch`): a daemon that finds a holder it did not start dials it
    /// to watch only when its command line has the word, because a session before
    /// it took any connection as a window that replaces the one before.
    public static let watchableWord = "--watchable"

    /// Reads a command line.
    ///
    /// - Parameters:
    ///   - arguments: The command line, with the program's own name first.
    ///   - folder: The folder a session that is asked for by name has its socket in,
    ///     or `nil` when there is none to look in: no name is read then.
    /// - Returns: `nil` for anything that is not one of the commands, also for a
    ///   session that is asked for by neither an absolute path nor a name.
    init?(arguments: [String], folder: String? = SessionFolder.current()) {
        let words = Array(arguments.dropFirst())

        guard let command = words.first else {
            return nil
        }

        guard words.count >= 2, let socket = Self.socket(of: words[1], in: folder) else {
            return nil
        }

        let options = Array(words.dropFirst(2))

        switch (command, options.count) {
        case ("start", 0):
            self = .start(socket: socket)

        case ("connect", 0):
            self = .connect(socket: socket)

        case ("end", 0):
            self = .end(socket: socket)

        case ("serve", 0):
            self = .serve(socket: socket, readyDescriptor: nil)

        case ("serve", 2...):
            guard options[0] == Self.readyOption, let descriptor = Int32(options[1]), descriptor >= 0 else {
                return nil
            }

            // A holder of the catalog's starts its shell by itself.
            var rest = Array(options.dropFirst(2))

            if rest.first == Self.watchableWord {
                rest.removeFirst()
            }

            guard rest.isEmpty || HolderShell(words: rest) != nil else {
                return nil
            }

            self = .serve(socket: socket, readyDescriptor: descriptor, shell: HolderShell(words: rest))

        default:
            return nil
        }
    }

    /// The path of the socket of a session as it is asked for: the path itself, or
    /// for a name the socket of that name in the folder.
    private static func socket(of session: String, in folder: String?) -> String? {
        if session.hasPrefix("/") {
            return session
        }

        guard let folder, SessionFolder.isName(session) else {
            return nil
        }

        return SessionFolder.socket(named: session, in: folder)
    }

    /// The socket the command is about.
    var socket: String {
        switch self {
        case .start(let socket), .serve(let socket, _, _), .connect(let socket), .end(let socket):
            socket
        }
    }
}
