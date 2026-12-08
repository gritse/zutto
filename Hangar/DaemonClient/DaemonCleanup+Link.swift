//
//  DaemonCleanup+Link.swift
//  Hangar
//

import os
import HangarRelay

// The stable link at launch: Hangar on another Mac reaches this one's agent through
// it, so it leads to the copy that keeps the catalog. The daemon that takes the
// catalog points it at itself; the app sees to it at launch, in case the link was
// lost or never made, and never points it at another copy than the keeper, which an
// older Hangar launched later would otherwise do to a retired copy.

extension DaemonCleanup {
    /// Points the link at the copy that keeps the catalog, or, when no agent says
    /// which, at this app's copy when the link leads nowhere.
    func keepLink(keeper: DaemonHello?) {
        let copies = jobs.copies()
        let linked = jobs.linkedCopy()
        let target: DaemonPlace?

        if let build = keeper?.build {
            target = copies.first { $0.agent.text == build }
        } else if linked == nil {
            target = copies.first { $0.agent == current }
        } else {
            target = nil
        }

        guard let target, target.agent != linked else {
            return
        }

        do throws(DaemonJobError) {
            try jobs.link(to: target)

            logger.notice("The link to Hangar Agent leads to \(target.label, privacy: .public)")
        } catch {
            logger.error("\(error.message, privacy: .public)")
        }
    }
}
