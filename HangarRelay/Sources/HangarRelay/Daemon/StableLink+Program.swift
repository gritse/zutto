//
//  StableLink+Program.swift
//  Hangar
//

import Foundation

// The program as it was started through the link: the system does not follow the link
// for `Bundle.main`, so the copy, and the build it belongs to, are found from the
// program's own path with every link in it followed.

public nonisolated extension StableLink {
    /// The bundle of Hangar Agent whose program is at a path, the path being the
    /// link or the program itself: `nil` when the path, with every link in it
    /// followed, is not the program of a bundle.
    static func bundle(ofProgram path: String) -> String? {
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
    /// to, its links followed, by the bundle's identifier; `nil` when the path leads
    /// to no bundle, or one whose identifier cannot be read.
    static func build(ofProgram path: String?) -> SessionBuild? {
        guard let bundle = path.flatMap(Self.bundle(ofProgram:)), let identifier = Bundle(path: bundle)?.bundleIdentifier else {
            return nil
        }

        return SessionBuild(bundleIdentifier: identifier)
    }

    /// Hangar's build of this program, which may have been started through the
    /// link, or `nil` when it cannot be told.
    static var buildOfThisProgram: SessionBuild? {
        build(ofProgram: thisProgram)
    }
}
