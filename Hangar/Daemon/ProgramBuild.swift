//
//  ProgramBuild.swift
//  Hangar
//

import Foundation

/// Which build of Hangar's program a process runs, as a text two processes compare:
/// the app and the daemon it finds running.
///
/// The daemon outlives the app, and an update replaces the app's files under it: the
/// daemon then still runs the old program. The app tells by this, and has the daemon
/// start again from the file that is there now.
///
/// It is the identity of the files, not of the code: the device and number of each
/// file, its size and when it was written. A file that was replaced differs in all of
/// them. The program is a small stub that only loads Hangar's code from the framework
/// in the app (`HangarProgram/main.swift`), and it can stay the same file from one
/// build to the next, so the framework's is read too.
///
/// It is read once, when the program starts: later the file at the path can be
/// another build's.
nonisolated struct ProgramBuild: Equatable, Sendable {
    /// What is compared, and what the daemon says in its `hello`.
    let text: String

    /// Where the framework with Hangar's code is, from the folder the program is in.
    static let codeFromProgramFolder = "../Frameworks/HangarKit.framework/HangarKit"

    /// A build that says this of itself, as a daemon's `hello` carries it.
    init(text: String) {
        self.text = text
    }

    /// Reads which build the program at a path is.
    ///
    /// - Returns: `nil` when nothing can be read at the path.
    init?(executable path: String) {
        guard let program = Self.identity(of: path) else {
            return nil
        }

        let folder = (path as NSString).deletingLastPathComponent
        let code = Self.identity(of: (folder as NSString).appendingPathComponent(Self.codeFromProgramFolder))

        text = [program, code].compactMap(\.self).joined(separator: "+")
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
