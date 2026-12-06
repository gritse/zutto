//
//  SessionBuild.swift
//  Hangar
//

/// Which build of Hangar a session belongs to, which decides the folder its socket is
/// in. A debug build and a release build keep their sessions apart, so that trying
/// one never ends or takes over what runs in the other, and the tests have a folder
/// that neither uses.
///
/// A session says where it is by the folder's name, which is what the layout keeps: a
/// build finds a session wherever it was started, and starts its own in its own folder.
public nonisolated enum SessionBuild: String, Hashable, Sendable, CaseIterable {
    case release = "hangar"
    case debug = "hangar-debug"

    /// Only the unit tests start sessions here (`SessionSandbox`).
    case tests = "hangar-tests"

    /// The name of the folder this build's sockets are in, inside the user's
    /// temporary folder. Short, because a socket's path holds 103 bytes.
    public var folder: String {
        rawValue
    }

    /// The build a program with this bundle identifier is: a debug build's has
    /// `debug` as one of its parts, the app's at its end
    /// (`com.secfolder.Hangar.debug`), Hangar Agent's before `agent`. A program
    /// without an identifier counts as a release build.
    public init(bundleIdentifier: String?) {
        let parts = bundleIdentifier?.split(separator: ".") ?? []

        self = parts.contains("debug") ? .debug : .release
    }

    /// The build that keeps its sockets in a folder of this name, or `nil` when
    /// none does.
    public init?(folder: String) {
        self.init(rawValue: folder)
    }
}
