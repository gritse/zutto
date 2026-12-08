//
//  DaemonCleanup+Link.swift
//  Hangar
//

import os
import HangarRelay

// The stable link at launch: Hangar on another Mac reaches this one's agent through
// it, so it leads to the copy that keeps the catalog. The daemon that takes the
// catalog points it at itself; the app sees to it at launch, in case the link was
// lost or never made, and never points it at another copy than the keeper, nor away
// from a copy that comes after the keeper, which is about to take the catalog over.

extension DaemonCleanup {
    /// Points the link at the copy that keeps the catalog, unless it leads to one
    /// later in `AgentOrder`; or, when no agent says which keeps it, at this app's
    /// copy when the link leads nowhere.
    func keepLink(keeper: DaemonHello?) {
        let copies = jobs.copies()
        let linked = jobs.linkedCopy()

        guard let target = linkTarget(keeper: keeper, linked: linked, copies: copies), target.agent != linked else {
            return
        }

        do throws(DaemonJobError) {
            try jobs.link(to: target)

            logger.notice("The link to Hangar Agent leads to \(target.label, privacy: .public)")
        } catch {
            logger.error("\(error.message, privacy: .public)")
        }
    }

    /// The copy the link is to lead to, or `nil` to leave it as it is.
    private func linkTarget(keeper: DaemonHello?, linked: ProgramBuild?, copies: [DaemonPlace]) -> DaemonPlace? {
        guard let keeper, let build = keeper.build else {
            return linked == nil ? copies.first { $0.agent == current } : nil
        }

        guard let keeping = copies.first(where: { $0.agent.text == build }) else {
            logger.notice("The copy that keeps the catalog, \(build, privacy: .public), is not among this build's copies: the link is left as it is")

            return nil
        }

        if let linkedPlace = copies.first(where: { $0.agent == linked }),
           let theirs = keeper.order, let linkedOrder = jobs.order(of: linkedPlace), linkedOrder > theirs {
            return nil
        }

        return keeping
    }
}
