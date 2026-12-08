//
//  StableLink.swift
//  Hangar
//

import Foundation

/// The one name by which Hangar on another Mac reaches this Mac's agent through `ssh`,
/// whichever copy of the agent keeps the catalog: a symbolic link to the program of
/// that copy, beside the copies' folder.
///
/// ```
/// ~/Library/Application Support/Hangar/bin/hangar-session ─► Agents/<build>/Hangar Agent.app/Contents/MacOS/Hangar Agent
/// ssh mac '"$HOME/Library/Application Support/Hangar/bin/hangar-session" connect'
/// ```
///
/// A debug build has its own in `Hangar.debug/`. The daemon that takes the catalog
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

    /// The link of a build of Hangar, in Application Support.
    public static func path(of build: SessionBuild, in support: URL = .applicationSupportDirectory) -> String {
        support.appending(path: build.supportFolder).path + "/" + folderName + "/" + DaemonProgram.linkName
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

        // A dot first, as a copy being made has: nothing takes it for the link.
        let made = folder + "/." + DaemonProgram.linkName + "-" + UUID().uuidString

        guard symlink(target, made) == 0 else {
            throw .making(errno)
        }

        guard rename(made, link) == 0 else {
            let code = errno

            unlink(made)

            throw .renaming(code)
        }
    }

    /// Where the link points, as it says, or `nil` when there is no link.
    public static func target(of link: String) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: link)
    }

    /// The bundle of Hangar Agent whose program is at a path, the path being the
    /// link or the program itself: `nil` when the path, with every link in it
    /// followed, is not the program of a bundle.
    public static func bundle(ofProgram path: String) -> String? {
        guard let real = realpath(path, nil) else {
            return nil
        }

        defer {
            free(real)
        }

        let program = String(cString: real)
        let ending = "/" + DaemonProgram.executableInBundle

        guard program.hasSuffix(ending) else {
            return nil
        }

        return String(program.dropLast(ending.count))
    }
}

public nonisolated extension StableLink {
    /// This program's path as the system started it: the link's, when it was
    /// started through it. `nil` when the system does not say.
    static var thisProgram: String? {
        var size: UInt32 = 0

        _ = _NSGetExecutablePath(nil, &size)

        var path = [CChar](repeating: 0, count: Int(size) + 1)

        guard _NSGetExecutablePath(&path, &size) == 0 else {
            return nil
        }

        return String(cString: path)
    }

    /// Hangar's build that the copy of the agent whose program is at a path belongs
    /// to, its links followed, by the bundle's identifier; a release build when the
    /// path leads to no bundle, as for a program without an identifier.
    static func build(ofProgram path: String?) -> SessionBuild {
        let bundle = path.flatMap(Self.bundle(ofProgram:))

        return SessionBuild(bundleIdentifier: bundle.flatMap { Bundle(path: $0)?.bundleIdentifier })
    }

    /// Hangar's build of this program, which may have been started through the link.
    static var buildOfThisProgram: SessionBuild {
        build(ofProgram: thisProgram)
    }
}
