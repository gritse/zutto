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
        guard let target = StableLink.target(of: link), FileManager.default.fileExists(atPath: target) else {
            return nil
        }

        return copies().first { $0.executable == target }?.agent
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
