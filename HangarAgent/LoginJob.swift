//
//  LoginJob.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

/// The launch agent that starts Hangar Agent when the person logs in (0.6), so that
/// the sessions lost to a restart of the Mac are started again with no Hangar opened
/// (`CatalogKeeper+Restarting.swift`): the launch agent of the copy that keeps the
/// catalog, its file copied from beside the copy into `~/Library/LaunchAgents`, under
/// its own name.
///
/// ```
/// ~/Library/LaunchAgents/com.secfolder.Hangar.agent.<build>.plist
/// ```
///
/// The agent that takes the catalog points it at its own copy, as it points the
/// stable link (`StableLink`), and takes away every other of its build's there: one
/// launch agent starts at login, the one whose label the app finds loaded and
/// bootstraps no second time, and a copy taken over by a newer one is not started
/// at the next login. The system starts it only in a login with a window
/// (`gui/<uid>`): without one, nothing starts it, and a Hangar on another Mac tries
/// again by itself.
nonisolated struct LoginJob: Equatable, Sendable {
    /// The folder of the launch agents that start at login.
    let folder: String

    /// The file of the copy's launch agent, beside the copy, which the app wrote.
    let copyJob: String

    /// The labels of the copies of this build of Hangar, before the copy's build
    /// (`SessionBuild.agentLabelPrefix`).
    let prefix: String

    /// Why the login job could not be pointed at the copy.
    enum Failure: Error, Equatable {
        case missingCopyJob(String)
        case cannotWrite(String)
    }

    /// The person's folder of launch agents.
    static var usualFolder: String {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents").path
    }

    /// The login job of the copy of a bundle, the program's own: its file beside
    /// the bundle, named after its label.
    static func ofCopy(bundle: String, build: ProgramBuild, of hangar: SessionBuild, in folder: String = usualFolder) -> LoginJob {
        let copy = (bundle as NSString).deletingLastPathComponent

        return LoginJob(folder: folder, copyJob: copy + "/" + hangar.agentLabelPrefix + build.text + ".plist", prefix: hangar.agentLabelPrefix)
    }

    /// The file in the folder that starts the copy at login.
    var file: String {
        folder + "/" + (copyJob as NSString).lastPathComponent
    }

    /// The files of this build's login jobs in the folder, sorted.
    var files: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []

        return names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(".plist") }.sorted().map { folder + "/" + $0 }
    }

    /// Has the copy start at login, and no other copy of this build: its file is
    /// written unless the same is there, and every other is taken away.
    func point() throws(Failure) {
        guard let job = FileManager.default.contents(atPath: copyJob) else {
            throw .missingCopyJob(copyJob)
        }

        if FileManager.default.contents(atPath: file) != job {
            do {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                try job.write(to: URL(fileURLWithPath: file), options: .atomic)
            } catch {
                throw .cannotWrite("\(file): \(error.localizedDescription)")
            }
        }

        for other in files where other != file {
            try? FileManager.default.removeItem(atPath: other)
        }
    }
}
