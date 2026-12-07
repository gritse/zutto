//
//  SystemDaemonJobs+Leftovers.swift
//  Hangar
//

import Foundation
import os
import HangarRelay

// What the clean-up finds besides the old copies: a copy another app may be
// installing right now, the folder of a copy that was cut short, and the launch agent
// of the daemon Hangar had before Hangar Agent, which ran from inside the app.

extension SystemDaemonJobs {
    /// How long after a copy's folder or its launch agent's file changed another app
    /// may still be installing it.
    static let freshness = Duration.seconds(60)

    /// How long a folder a copy is being made in may take before it counts as left
    /// by an app that was ended meanwhile: longer than `ditto` has.
    static let unfinishedAge = Duration.seconds(600)

    /// The label of the launch agent the daemon Hangar had before Hangar Agent was
    /// registered with: the system's service management keeps it, and it would now
    /// start the app's own program, which has no daemon in it.
    static func retiredDaemonLabel(of build: SessionBuild) -> String {
        switch build {
        case .release: "com.secfolder.Hangar.daemon"
        case .debug: "com.secfolder.Hangar.debug.daemon"
        case .tests: "com.secfolder.Hangar.tests.daemon"
        }
    }

    func bootOutRetiredDaemon() async {
        let label = Self.retiredDaemonLabel(of: build)

        guard await isLoaded(label: label) else {
            return
        }

        do throws(DaemonJobError) {
            try await bootout(label: label)

            logger.notice("The launch agent of the daemon Hangar had before Hangar Agent was booted out: \(label, privacy: .public)")
        } catch {
            logger.error("The launch agent of the daemon Hangar had before Hangar Agent: \(error.message, privacy: .public)")
        }
    }

    func isFresh(_ place: DaemonPlace) -> Bool {
        [place.folder, place.plist].contains { path in
            Self.age(of: path).map { $0 < Self.freshness } ?? false
        }
    }

    func removeUnfinishedCopies() {
        guard (try? refuseInTests()) != nil else {
            return
        }

        let names = (try? FileManager.default.contentsOfDirectory(atPath: agents)) ?? []

        for name in names where Self.isUnfinishedCopy(name) {
            let path = agents + "/" + name

            guard let age = Self.age(of: path), age > Self.unfinishedAge else {
                continue
            }

            try? FileManager.default.removeItem(atPath: path)

            logger.notice("A copy of Hangar Agent that was cut short was removed: \(name, privacy: .public)")
        }
    }

    /// Whether a name is that of a folder a copy is being made in: a dot, a build,
    /// a dash and a UUID.
    static func isUnfinishedCopy(_ name: String) -> Bool {
        guard name.hasPrefix("."), let dash = name.firstIndex(of: "-") else {
            return false
        }

        let build = name[name.index(after: name.startIndex)..<dash]
        let rest = name[name.index(after: dash)...]

        return ProgramBuild.isBuild(String(build)) && UUID(uuidString: String(rest)) != nil
    }

    /// How long ago a file or folder last changed, or `nil` when nothing is there.
    static func age(of path: String) -> Duration? {
        guard let changed = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date else {
            return nil
        }

        return .seconds(Date.now.timeIntervalSince(changed))
    }
}
