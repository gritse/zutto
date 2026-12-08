//
//  SystemDaemonJobs+Link.swift
//  Hangar
//

import Foundation
import HangarRelay

// The stable link beside the copies (`StableLink`), through which Hangar on another
// Mac reaches this one's agent: `bin/hangar-session` beside `Agents/`.

extension SystemDaemonJobs {
    /// The link, beside the copies' folder.
    var link: String {
        StableLink.path(besideAgents: agents)
    }

    func linkedCopy() -> ProgramBuild? {
        guard let target = StableLink.target(of: link), FileManager.default.fileExists(atPath: link) else {
            return nil
        }

        // Both with their links followed: the agents' folder may be named through one.
        let resolved = ProgramProcesses.resolved(target.hasPrefix("/") ? target : (link as NSString).deletingLastPathComponent + "/" + target)

        return copies().first { ProgramProcesses.resolved($0.executable) == resolved }?.agent
    }

    func link(to place: DaemonPlace) throws(DaemonJobError) {
        try refuseInTests()

        do throws(StableLink.Failure) {
            try StableLink.point(link, at: place.executable)
        } catch {
            throw .link(reason: error.message)
        }
    }
}
