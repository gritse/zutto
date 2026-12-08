//
//  DaemonCleanup+Leftovers.swift
//  Hangar
//

import Darwin
import os
import HangarRelay

// "End All Sessions and Quit" on this Mac: what is left of Hangar Agent once its
// agent ended every session of the catalog. Every copy's launch agent is booted out,
// with the one of the daemon Hangar had before Hangar Agent, and every login job is
// taken away, so that nothing starts again before Hangar does. And the holders that
// older Hangars left, which no catalog has, are nobody's: a relay tab an older Hangar
// dropped, or one of the daemon that ran inside the app. They are found by the same
// look as the agent's (`ProgramProcesses.holders(inside:)`: this user's, a program
// with "hangar" in its name, serving a socket in this build's sessions' folder, so
// never another build's or another user's), and ended only when the person said so.

extension DaemonCleanup {
    /// How old a holder is before it counts as left behind: one younger may be
    /// a session being started that the window does not know yet.
    static let leftoverAge = Duration.seconds(15)

    /// | Its socket | Its age | Left behind |
    /// |---|---|---|
    /// | a session of this Mac's catalog | any | no |
    /// | another | under `leftoverAge` | no |
    /// | another | `leftoverAge` or more | yes |
    static func isLeftover(_ holder: HolderProcess, besides sockets: Set<String>, at now: UInt64) -> Bool {
        !sockets.contains(holder.socket) && holder.age(at: now) >= leftoverAge
    }

    func leftovers(besides sockets: Set<String>) -> [HolderProcess] {
        let now = HolderProcess.now()

        return (holders() ?? []).filter { Self.isLeftover($0, besides: sockets, at: now) }
    }

    func endEverything(leftovers: [HolderProcess]) async {
        for place in jobs.copies() where await jobs.isLoaded(place) {
            do throws(DaemonJobError) {
                try await jobs.bootout(place)

                logger.notice("The launch agent of a copy of Hangar Agent was booted out: \(place.label, privacy: .public)")
            } catch {
                logger.error("The launch agent of a copy of Hangar Agent was not booted out: \(error.message, privacy: .public)")
            }
        }

        await jobs.bootOutRetiredDaemon()
        jobs.removeLoginJobs()

        await endHolders(leftovers)
    }

    /// Tells each holder that still runs to end (SIGTERM), and kills those still
    /// there after a holder's end time.
    static func end(_ holders: [HolderProcess]) async {
        let running = holders.filter(\.runs)

        for holder in running {
            kill(holder.pid, SIGTERM)
        }

        let deadline = ContinuousClock.now + HolderProcess.endTime

        while running.contains(where: \.runs), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(100))
        }

        for holder in running where holder.runs {
            kill(holder.pid, SIGKILL)
        }
    }
}
