//
//  LoginJob.swift
//  Zutto
//

import Foundation

/// The launch agent that starts Zutto Agent when the person logs in (0.6), so that
/// the sessions lost to a restart of the Mac are started again with no Zutto opened
/// (`CatalogKeeper+Restarting.swift`): the launch agent of the copy that keeps the
/// catalog, its file copied from beside the copy into `~/Library/LaunchAgents`, under
/// its own name.
///
/// ```
/// ~/Library/LaunchAgents/com.secfolder.Zutto.agent.<build>.plist
/// ```
///
/// The agent that takes the catalog points it at its own copy, as it points the
/// stable link (`StableLink`), and takes away every other of its build's there: one
/// launch agent starts at login, the one whose label the app finds loaded and
/// bootstraps no second time, and a copy taken over by a newer one is not started
/// at the next login. The system starts it only in a login with a window
/// (`gui/<uid>`): without one, nothing starts it, and a Zutto on another Mac tries
/// again by itself. The app takes them all away at its launch while sessions are not
/// switched on (`background-sessions`), and a copy's with the copy, never booting a
/// live agent out (`DaemonCleanup`). Whoever takes it away puts it back: at a launch
/// with sessions switched on, the app puts the file of the copy that keeps the
/// catalog there when it is missing (`put`), as an agent that ran on through the
/// time they were off took the catalog long ago, and points nothing again.
public nonisolated struct LoginJob: Equatable, Sendable {
    /// The folder of the launch agents that start at login.
    public let folder: String

    /// The file of the copy's launch agent, beside the copy, which the app wrote.
    public let copyJob: String

    /// The labels of the copies of this build of Zutto, before the copy's build
    /// (`SessionBuild.agentLabelPrefix`).
    public let prefix: String

    /// Why the login job could not be pointed at the copy.
    public enum Failure: Error, Equatable {
        case missingCopyJob(String)
        case cannotWrite(String)
    }

    /// The person's folder of launch agents.
    public static var usualFolder: String {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents").path
    }

    /// The login job of the copy of a bundle, the program's own: its file beside
    /// the bundle, named after its label.
    public static func ofCopy(bundle: String, build: ProgramBuild, of zutto: SessionBuild, in folder: String = usualFolder) -> LoginJob {
        let copy = (bundle as NSString).deletingLastPathComponent

        return LoginJob(folder: folder, copyJob: copy + "/" + zutto.agentLabelPrefix + build.text + ".plist", prefix: zutto.agentLabelPrefix)
    }

    /// The file in the folder that starts the copy at login.
    public var file: String {
        folder + "/" + (copyJob as NSString).lastPathComponent
    }

    /// The files of this build's login jobs in the folder, sorted.
    public var files: [String] {
        Self.files(prefix: prefix, in: folder)
    }

    /// The files of the login jobs of a build of Zutto in a folder, sorted.
    public static func files(prefix: String, in folder: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []

        return names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(".plist") }.sorted().map { folder + "/" + $0 }
    }

    /// Whether the copy's file is in the folder.
    public var isThere: Bool {
        FileManager.default.fileExists(atPath: file)
    }

    /// Has the copy start at login, and no other copy of this build: its file is
    /// written unless the same is there, and every other is taken away. For the
    /// copy that keeps the catalog to say of itself.
    public func point() throws(Failure) {
        try put()

        for other in files where other != file {
            try? FileManager.default.removeItem(atPath: other)
        }
    }

    /// Has the copy start at login, whatever another copy does: its file is written
    /// unless the same is there, and no other is taken away. For whoever is not the
    /// copy itself, as another copy may be taking the catalog over at that moment,
    /// whose own file must stay.
    public func put() throws(Failure) {
        guard let job = FileManager.default.contents(atPath: copyJob) else {
            throw .missingCopyJob(copyJob)
        }

        guard FileManager.default.contents(atPath: file) != job else {
            return
        }

        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try job.write(to: URL(fileURLWithPath: file), options: .atomic)
        } catch {
            throw .cannotWrite("\(file): \(error.localizedDescription)")
        }
    }

    /// Takes away a login job's file by its label, when it is there. The agent it
    /// started runs on: only the next login does not start it.
    public static func remove(label: String, in folder: String) {
        try? FileManager.default.removeItem(atPath: folder + "/" + label + ".plist")
    }
}
