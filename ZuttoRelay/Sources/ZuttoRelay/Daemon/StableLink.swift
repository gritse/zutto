//
//  StableLink.swift
//  Zutto
//

import Foundation

/// The one name by which Zutto on another Mac reaches this Mac's agent through `ssh`,
/// whichever copy of the agent keeps the catalog: a symbolic link to the program of
/// that copy, beside the copies' folder.
///
/// ```
/// ~/Library/Application Support/Zutto/bin/zutto-session ─► Agents/<build>/Zutto Agent.app/Contents/MacOS/Zutto Agent
/// ssh mac '"$HOME/Library/Application Support/Zutto/bin/zutto-session" connect'
/// ```
///
/// A debug build has its own in `Zutto.debug/`. The daemon that takes the catalog
/// points it at its own program, and the app at launch at the copy that keeps the
/// catalog, so that it never leads to a copy that is about to be removed. It is made
/// under a name of its own and renamed over the one there, so that whoever runs it
/// finds the one before or the new one, never none.
///
/// The system does not follow the link to find the program's bundle (`Bundle.main`
/// is the link's folder then): the program finds its copy with `realpath(3)`.
public nonisolated enum StableLink {
    /// What could not be done, with the system's `errno`.
    public enum Failure: Error, Equatable {
        /// The link's folder could not be made.
        case folder(Int32)

        /// The new link could not be made.
        case making(Int32)

        /// The new link could not be renamed over the one there.
        case renaming(Int32)

        /// The failure in words, for a log.
        public var message: String {
            switch self {
            case .folder(let code):
                "the link's folder could not be made: \(String(cString: strerror(code)))"

            case .making(let code):
                "the link could not be made: \(String(cString: strerror(code)))"

            case .renaming(let code):
                "the link could not be put in place: \(String(cString: strerror(code)))"
            }
        }
    }

    /// The folder the link is in, beside the copies' folder.
    static let folderName = "bin"

    /// The link of a build of Zutto, in Application Support.
    public static func path(of build: SessionBuild, in support: URL = .applicationSupportDirectory) -> String {
        folder(of: build, in: support) + "/" + DaemonProgram.linkName
    }

    /// The folder of a build's links, in Application Support: `zutto-session`'s, and
    /// that of `zutto`, the app's tool, which the app points at itself at launch.
    public static func folder(of build: SessionBuild, in support: URL = .applicationSupportDirectory) -> String {
        support.appending(path: build.supportFolder).path + "/" + folderName
    }

    /// The link beside a folder of copies, `…/Agents`.
    public static func path(besideAgents agents: String) -> String {
        (agents as NSString).deletingLastPathComponent + "/" + folderName + "/" + DaemonProgram.linkName
    }

    /// Points the link at a program: a new link under a name of its own, renamed over
    /// the one there. Its folder is made when it is not there.
    public static func point(_ link: String, at target: String) throws(Failure) {
        let folder = (link as NSString).deletingLastPathComponent

        guard mkdir(folder, 0o755) == 0 || errno == EEXIST else {
            throw .folder(errno)
        }

        sweep(folder)

        // A dot first, as a copy being made has: nothing takes it for the link.
        let made = folder + "/" + madePrefix + UUID().uuidString

        guard symlink(target, made) == 0 else {
            throw .making(errno)
        }

        guard rename(made, link) == 0 else {
            let code = errno

            unlink(made)

            throw .renaming(code)
        }
    }

    /// How a link being made begins.
    static let madePrefix = "." + DaemonProgram.linkName + "-"

    /// How long a link being made may be there before it counts as left behind by
    /// one that was cut short.
    static let madeLimit: TimeInterval = 60

    /// Removes the links being made that were left behind.
    static func sweep(_ folder: String) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []

        for name in names where name.hasPrefix(madePrefix) {
            let path = folder + "/" + name
            var status = stat()

            guard lstat(path, &status) == 0, Date().timeIntervalSince1970 - TimeInterval(status.st_mtimespec.tv_sec) > madeLimit else {
                continue
            }

            unlink(path)
        }
    }

    /// Where the link points, as it says, or `nil` when there is no link.
    public static func target(of link: String) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: link)
    }
}
