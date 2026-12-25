//
//  DaemonCleanup+Link.swift
//  Zutto
//

import os
import ZuttoRelay

// The stable link at launch: Zutto on another Mac reaches this one's agent through
// it, so it leads to the copy that keeps the catalog. The daemon that takes the
// catalog points it at itself; the app sees to it at launch, in case the link was
// lost or never made, and never points it at another copy than the keeper, nor away
// from a copy that comes after the keeper, which is about to take the catalog over.
//
// The login job at launch (`LoginJob`) is the same story: the daemon that takes the
// catalog puts its own where it starts at login, and the app takes them all away at
// a launch with sessions switched off, without ending the agent. Switched on again,
// the app finds that agent and uses it, and that agent took the catalog long ago: it
// puts nothing there again, and after the next restart of the Mac no tab would come
// back until Zutto is opened. So the app that took it away puts it back.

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

            logger.notice("The link to Zutto Agent leads to \(target.label, privacy: .public)")
        } catch {
            logger.error("\(error.message, privacy: .public)")
        }
    }

    /// Puts the login job of the copy that keeps the catalog back where it starts at
    /// login, when it is missing: only the keeper's, as the agent's socket says, and
    /// only when it is a copy of this build. No other copy's is taken away, as the
    /// keeper itself does when it takes the catalog.
    ///
    /// Not when nobody answers: an agent that starts then puts its own there. And not
    /// for a keeper that this app's own copy comes after: that copy is about to take
    /// the catalog over, and one of an older copy put there now would have both
    /// start at the next login.
    ///
    /// One that is there is left as it is, also one the person switched off in the
    /// system's Login Items, which leaves the file where it is.
    func keepLoginJob(keeper: DaemonHello?) {
        let copies = jobs.copies()

        guard let keeper, let build = keeper.build, let keeping = copies.first(where: { $0.agent.text == build }) else {
            return
        }

        if let own = copies.first(where: { $0.agent == current }), own != keeping,
           let theirs = keeper.order, let ours = jobs.order(of: own), ours > theirs {
            return
        }

        guard !jobs.hasLoginJob(keeping) else {
            return
        }

        do throws(DaemonJobError) {
            try jobs.putLoginJob(of: keeping)

            logger.notice("Zutto Agent starts at login again: \(keeping.label, privacy: .public)")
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
