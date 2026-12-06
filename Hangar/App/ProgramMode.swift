//
//  ProgramMode.swift
//  Hangar
//

/// What Hangar's program was started to be, when that is not the app with its window.
///
/// The one program in `Contents/MacOS` is three things, told apart by its first
/// argument:
///
/// | Command line | What it is |
/// |---|---|
/// | `Hangar` | The app. Also with any arguments the system or Xcode adds, which start with a dash. |
/// | `Hangar session start\|serve\|connect\|end <session>` | A session's program, as `hangar-session` is on Linux |
///
/// A session has to be this program and no helper beside it: what macOS grants
/// Hangar, it grants by the program that answers for a process, and a helper is
/// another program to it (`docs/server-research.md`, section 12.10).
///
/// Only the first argument decides. Whatever comes after `session` is read by the
/// session's own code, which also says how it is started when that cannot be read.
nonisolated enum ProgramMode: Equatable, Sendable {
    /// A session's program. What it is asked to do is in the arguments from the
    /// word `session` on, which stands where a program's own name is otherwise.
    case session(arguments: [String])

    /// The word that asks for a session's program.
    static let sessionWord = "session"

    /// Reads a command line.
    ///
    /// - Parameter arguments: The command line, with the program's own name first.
    /// - Returns: `nil` when the program was started to be the app.
    init?(arguments: [String]) {
        guard arguments.count >= 2 else {
            return nil
        }

        switch arguments[1] {
        case Self.sessionWord:
            self = .session(arguments: Array(arguments.dropFirst()))

        default:
            return nil
        }
    }
}
