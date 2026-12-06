//
//  ProgramBuild.swift
//  Hangar
//

import Darwin

/// Which build of Hangar's program a process runs, as a text two processes compare:
/// the app and the daemon it finds running.
///
/// The daemon outlives the app, and an update replaces the app's files under it: the
/// daemon then still runs the old program. The app tells by this, and has the daemon
/// start again from the file that is there now.
///
/// It is the identity of the program's file, not of its code: the device and number
/// of the file, its size and when it was written. A file that was replaced differs
/// in all of them.
///
/// It is read once, when the program starts: later the file at the path can be
/// another build's.
public nonisolated struct ProgramBuild: Equatable, Sendable {
    /// What is compared, and what the daemon says in its `hello`.
    public let text: String

    /// A build that says this of itself, as a daemon's `hello` carries it.
    public init(text: String) {
        self.text = text
    }

    /// Reads which build the program at a path is.
    ///
    /// - Returns: `nil` when nothing can be read at the path.
    public init?(executable path: String) {
        guard let program = Self.identity(of: path) else {
            return nil
        }

        text = program
    }

    /// Which file is at a path, and how it was last written, or `nil` when none is.
    private static func identity(of path: String) -> String? {
        var status = stat()

        guard stat(path, &status) == 0 else {
            return nil
        }

        let written = status.st_mtimespec

        return "\(status.st_dev).\(status.st_ino).\(status.st_size).\(written.tv_sec).\(written.tv_nsec)"
    }
}
